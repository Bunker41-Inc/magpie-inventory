require "application_system_test_case"

# The native apps, here Chrome with the iOS app's user agent. Hotwire Native
# shows a visit to another URL as a new screen, so filters, toggles and search
# must update the page in place (lib/native_in_place.js): Turbo morphs it.
class NativeInPlaceTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 430, 932 ], options: { name: :native_chrome } do |options|
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--user-agent=Magpie iOS/1.0.0; Hotwire Native iOS; Turbo Native iOS")
  end

  setup do
    @org, @user, = setup_org
    @org.update!(features: %w[purchasing])
    sign_in_as @user
  end

  # Hotwire Native's adapter (hotwire-native-ios turbo.js visitProposedToLocation):
  # a visit to the page's own URL is refreshed in the page; any other becomes a
  # native proposal, which the app shows as a new screen. Recorded here.
  LIKE_HOTWIRE_NATIVE = <<~JS
    window.newScreens = []
    const adapter = Turbo.session.adapter
    const propose = adapter.visitProposedToLocation.bind(adapter)
    adapter.visitProposedToLocation = (location, options) => {
      if (Turbo.navigator.location?.href === location.href) {
        Turbo.navigator.startVisit(location, Turbo.navigator.restorationIdentifier, options)
      } else {
        window.newScreens.push(location.pathname + location.search)
        propose(location, options)
      }
    }
  JS

  def like_the_app = execute_script(LIKE_HOTWIRE_NATIVE)
  def new_screens = evaluate_script("window.newScreens")

  # A morph keeps the page's elements; a new page (or screen) replaces them.
  def mark_page = execute_script("document.getElementById('main').keptAcrossUpdates = true")
  def same_page? = evaluate_script("document.getElementById('main').keptAcrossUpdates === true")

  test "a toggle updates the page in place, and the address follows" do
    @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Supply Co"))
    visit in_org(@org, "/purchase_orders")
    assert_selector "body.native"
    like_the_app
    mark_page
    click_on "Draft"
    assert_current_path in_org(@org, "/purchase_orders?status=draft")
    assert_selector ".segmented a[aria-current=true]", text: "Draft"
    assert same_page?, "morphed in place"
    assert_empty new_screens
  end

  test "search results arrive in place and the search box keeps the keyboard" do
    create_item(@org, name: "Gloves")
    visit in_org(@org, "/search")
    like_the_app
    mark_page
    find("input[name=q]").send_keys("Glo")
    assert_selector "a", text: "Gloves"
    assert_current_path(/q=Glo/)
    assert same_page?
    assert_empty new_screens
    assert_equal "q", evaluate_script("document.activeElement.name"), "still focused"
  end

  test "switching categories in the strip stays in place; going into a category inside one is a new screen" do
    shelf = @org.categories.create!(name: "Shelf A")
    @org.categories.create!(name: "Shelf B")
    bin = @org.categories.create!(name: "Bin 1", parent: shelf)
    visit in_org(@org, "/items")
    like_the_app
    mark_page
    find("nav[aria-label=Categories] a", text: "Shelf A").click
    assert_current_path in_org(@org, "/items?category=#{shelf.id}")
    assert_selector "nav[aria-label=Categories] a[aria-current=page]", text: "Shelf A"
    assert same_page?
    assert_empty new_screens

    find("#subcategories-heading + * a", text: "Bin 1").click
    assert_current_path in_org(@org, "/items?category=#{bin.id}")
    assert_equal [ in_org(@org, "/items?category=#{bin.id}") ], new_screens
  end

  test "the next page of a list arrives in place and starts at the top" do
    100.times { |i| create_item(@org, name: format("Part %03d", i + 1)) }
    visit in_org(@org, "/items")
    like_the_app
    mark_page
    execute_script("window.scrollTo(0, document.body.scrollHeight)")
    assert evaluate_script("window.scrollY").positive?
    click_on "Next"
    assert_current_path in_org(@org, "/items?page=2")
    assert_selector "a", text: "Part 100"
    assert same_page?, "morphed in place"
    assert_empty new_screens
    assert_equal 0, evaluate_script("window.scrollY"), "the new page starts at the top"
  end

  test "another page is still a new page" do
    item = create_item(@org, name: "Gloves")
    visit in_org(@org, "/items")
    like_the_app
    click_on "Gloves"
    assert_current_path in_org(@org, "/items/#{item.id}")
    assert_equal [ in_org(@org, "/items/#{item.id}") ], new_screens
  end
end
