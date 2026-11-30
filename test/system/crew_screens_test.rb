require "application_system_test_case"

# Crew screens in a browser (ADR-033): a shift's waste logged on a phone, the
# menu in the tab bar's More sheet, and the same flow in the native apps,
# where it must stay on one screen instead of stacking a new one per entry.
class CrewScreensTest < ApplicationSystemTestCase
  setup do
    @org, = setup_org(use_case: "cafe", features: %w[lots purchasing])
    @cafe = create_location(@org, name: "Queen St", kind: "store")
    @milk = create_item(@org, name: "Oat milk")
    stock!(@milk, @cafe, 12)
    @crew_user = create_user(name: "Sam Crew")
    add_member(@org, @crew_user, "crew", locations: [ @cafe ])
    sign_in_as @crew_user
  end

  teardown { page.current_window.resize_to(1400, 1000) }

  test "on a phone: Today, log waste, see it listed, and the menu in More" do
    page.current_window.resize_to(390, 844)
    visit in_org(@org, "/")
    assert_selector "h1", text: "Today"
    click_on "Log waste"
    find("input[name=q]").send_keys("oat")
    find("a", text: "Oat milk").click
    find("label", text: "Expired").click
    find("button[aria-label=Increase]").click
    click_on "Log waste"
    assert_text "Logged 2 ea of Oat milk as expired."
    assert_selector "section[aria-labelledby=waste-today] .row", text: "Oat milk"
    assert_equal 10, level(@milk, @cafe)

    find("a.tab-item", text: "More").click
    within("dialog#more-menu") do
      assert_link "Log waste"
      assert_link "Delivery arrived"
      assert_no_link "Reports"
    end
    overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    assert_operator overflow, :<=, 0
  end
end

# The same, in the native apps (Chrome with the iOS app's user agent).
class CrewScreensNativeTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 430, 932 ], options: { name: :native_chrome } do |options|
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--user-agent=Magpie iOS/1.0.0; Hotwire Native iOS; Turbo Native iOS")
  end

  setup do
    @org, = setup_org(use_case: "cafe")
    @cafe = create_location(@org, name: "Queen St", kind: "store")
    @milk = create_item(@org, name: "Oat milk")
    stock!(@milk, @cafe, 12)
    @crew_user = create_user(name: "Sam Crew")
    add_member(@org, @crew_user, "crew", locations: [ @cafe ])
    sign_in_as @crew_user
  end

  # Hotwire Native's adapter, as in native_in_place_test: a proposal for the
  # page's own URL is refreshed in the page; any other is a native screen,
  # recorded with its action (advance pushes a screen; replace swaps it).
  LIKE_HOTWIRE_NATIVE = <<~JS
    window.proposals = []
    const adapter = Turbo.session.adapter
    const propose = adapter.visitProposedToLocation.bind(adapter)
    adapter.visitProposedToLocation = (location, options) => {
      if (Turbo.navigator.location?.href === location.href) {
        Turbo.navigator.startVisit(location, Turbo.navigator.restorationIdentifier, options)
      } else {
        window.proposals.push(`${options.action || "advance"} ${location.pathname}${location.search}`)
        propose(location, options)
      }
    }
  JS

  test "in the native apps, choosing the item and saving stay on the waste screen" do
    visit in_org(@org, "/waste")
    assert_selector "body.native"
    execute_script(LIKE_HOTWIRE_NATIVE)
    find("input[name=q]").send_keys("oat")
    find("a", text: "Oat milk").click
    assert_selector "label", text: "Went bad"
    assert_empty evaluate_script("window.proposals"), "the item is chosen in place"

    find("label", text: "Went bad").click
    click_on "Log waste"
    assert_text "Logged 1 ea of Oat milk as went bad."
    assert_equal [ "replace #{in_org(@org, '/waste')}" ], evaluate_script("window.proposals"), "saving swaps the screen, never stacks one"
    assert_equal 11, level(@milk, @cafe)
  end
end
