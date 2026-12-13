require "test_helper"

# The native apps show the web pages under their own title and tab bars.
class NativeLayoutTest < ActionDispatch::IntegrationTest
  NATIVE = { "User-Agent" => "Magpie iOS/1.0.0; Hotwire Native iOS; Turbo Native iOS; bridge-components: [barcode-scanner]" }.freeze
  WEB_VIEWPORT = "width=device-width,initial-scale=1,viewport-fit=cover".freeze
  NATIVE_VIEWPORT = "width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no".freeze

  setup { @org, @user, = setup_org }

  # With viewport-fit=cover, WebKit leaves the top of the page under the
  # native title bar instead of keeping content clear of it. The apps don't
  # zoom (ADR-094); browsers do.
  test "the installed web app draws under the status bar; the native apps keep content below their title bar and don't zoom" do
    get new_user_session_path
    assert_select "meta[name=viewport][content=?]", WEB_VIEWPORT
    get new_user_session_path, headers: NATIVE
    assert_select "meta[name=viewport][content=?]", NATIVE_VIEWPORT

    sign_in @user
    get "/o/#{@org.slug}/"
    assert_select "meta[name=viewport][content=?]", WEB_VIEWPORT
    get "/o/#{@org.slug}/", headers: NATIVE
    assert_select "meta[name=viewport][content=?]", NATIVE_VIEWPORT
    assert_select "body.native"
  end

  test "the More tab lists everything that isn't a tab, with search, like the web's More sheet" do
    @org.update!(features: %w[purchasing])
    sign_in @user
    get "/go/more", headers: NATIVE
    assert_redirected_to "/o/#{@org.slug}/more"
    follow_redirect!(headers: NATIVE.dup)
    assert_response :success
    within_more = ->(text, path) { assert_select "nav[aria-label=More] a[href=?]", path, text: /#{text}/ }
    within_more.("Search", "/o/#{@org.slug}/search")
    within_more.("Locations", "/o/#{@org.slug}/locations")
    within_more.("Purchase orders", "/o/#{@org.slug}/purchase_orders")
    within_more.("Settings", "/o/#{@org.slug}/settings")
    within_more.("Notifications", "/o/#{@org.slug}/notifications")
    within_more.("Your account", "/o/#{@org.slug}/account")
    assert_select "a[href=?]", "/o/#{@org.slug}/organizations", text: "Switch"

    get "/o/#{@org.slug}/items"
    assert_select "#more-menu nav[aria-label=More] a", text: /Purchase orders/, message: "the web sheet shows the same list"
  end

  # The title bar shows the page's short heading, so the page doesn't repeat
  # it, and the native back button replaces the web back links.
  test "in the native apps the title bar names the page; the web keeps its headings and back links" do
    item = create_item(@org, name: "Gloves & Mitts")
    sign_in @user
    o = "/o/#{@org.slug}"

    get "#{o}/items/#{item.id}"
    assert_select "title", "Gloves & Mitts · Magpie"
    assert_select "header a", text: "Items"
    assert_select "body:not(.native) h1", "Gloves & Mitts" # .native-sr-only only hides inside body.native
    get "#{o}/items/#{item.id}", headers: NATIVE
    assert_select "title", "Gloves & Mitts"
    assert_select "header a", text: "Items", count: 0
    assert_select "h1.native-sr-only", "Gloves & Mitts" # still a heading for VoiceOver

    get "#{o}/items/#{item.id}/history"
    assert_select "title", "History · Gloves & Mitts · Magpie"
    get "#{o}/items/#{item.id}/history", headers: NATIVE
    assert_select "title", { text: "History" }, "the short heading; the subtitle names the item"
    assert_select "header p", "Gloves & Mitts"

    get "#{o}/", headers: NATIVE
    assert_select "title", "Home"
    assert_select "h1:not(.native-sr-only)", /Good (morning|afternoon|evening)/, "the greeting stays"

    get "#{o}/items/new"
    assert_select "a", text: "Cancel"
    get "#{o}/items/new", headers: NATIVE
    assert_select "a", text: "Cancel", count: 0, message: "a modal: Done cancels"

    get "#{o}/settings/members"
    assert_select "title", "People · Magpie"
    get "#{o}/settings/members", headers: NATIVE
    assert_select "title", "People"
    assert_select "h1.native-sr-only", "Settings"
    assert_select "h2.native-sr-only", "People"
    assert_select "nav[aria-label=Settings] a", text: "Roles", message: "the section links stay"

    get "/account", headers: NATIVE
    assert_select "body.native h1.native-sr-only", "Your account"
    assert_select "a", text: "Back to app", count: 0
    assert_select "button", text: "Sign out"
  end

  # A Turbo "advance" visit pushes a new screen in the native apps; filters and
  # toggles replace the current one. The web keeps a history entry for each.
  test "in the native apps filters, toggles and pages update the screen in place" do
    @org.update!(features: %w[purchasing])
    sign_in @user
    o = "/o/#{@org.slug}"
    in_place = "a[data-turbo-action=replace]"

    get "#{o}/purchase_orders", headers: NATIVE
    assert_select ".segmented #{in_place}", text: "Draft"
    assert_select ".segmented a:not([data-turbo-action])", count: 0
    get "#{o}/purchase_orders"
    assert_select ".segmented a", text: "Draft"
    assert_select "[data-turbo-action]", count: 0, message: "the web is unchanged"

    get "#{o}/notifications", headers: NATIVE
    assert_select ".segmented #{in_place}", count: 2
    get "#{o}/items", headers: NATIVE
    assert_select ".segmented #{in_place}[title=Grid]"
    assert_select "form[method=get][data-turbo-action=replace]", message: "filter forms already replaced, on the web too"

    shelf = @org.categories.create!(name: "Shelf A")
    @org.categories.create!(name: "Shelf B")
    bin = @org.categories.create!(name: "Bin 1", parent: shelf)
    create_item(@org, name: "Gloves", category: bin)
    get "#{o}/items?category=#{shelf.id}", headers: NATIVE
    categories = "nav[aria-label=Categories]"
    assert_select "#{categories} #{in_place}", count: 3, message: "switching between All items, Shelf A and Shelf B"
    assert_select "#subcategories-heading + * a[href=?]:not([data-turbo-action])", "#{o}/items?category=#{bin.id}", message: "into a category inside it is a new screen"
    get "#{o}/items?category=#{shelf.id}"
    assert_select "#{categories} a[data-turbo-action]", count: 0, message: "the web is unchanged"

    50.times { |i| create_item(@org, name: "Item #{i}") } # a page is 50
    get "#{o}/items?view=list", headers: NATIVE
    assert_select "#{in_place}[rel=next]", "Next"
  end

  test "signing in: the native apps drop the logo row and keep Help in the footer" do
    get new_user_session_path
    assert_select "title", "Sign in · Magpie"
    assert_select "header a", text: "Help"
    get new_user_session_path, headers: NATIVE
    assert_select "title", "Sign in"
    assert_select "header", count: 0
    assert_select "footer a", text: "Help"
  end
end
