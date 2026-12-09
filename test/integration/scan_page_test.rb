require "test_helper"

# The Scan page (ADR-081): the counter's scanner head on its own, to see what a code is. The page's side of it; the
# scanner itself is in test/system/scan_page_test.rb.
class ScanPageTest < ActionDispatch::IntegrationTest
  NEW_APP = { "User-Agent" => "Magpie iOS/2.1.0; Hotwire Native iOS; Turbo Native iOS; bridge-components: [barcode-scanner haptics scan-head]" }.freeze

  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @gloves = create_item(@org, name: "Gloves", sku: "GLV-9")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    sign_in @user
  end

  def o = "/o/#{@org.slug}"

  test "it's a scanner head that looks codes up: window, tape and SCAN, opened at once by ?open=1, kept for offline use" do
    get "#{o}/scan"
    assert_response :success
    assert_select "[data-controller=lookup-scanner][data-lookup-scanner-url-value=?]", "#{o}/scan.json" do
      assert_select ".device[data-controller=scan-head][data-scan-head-mode-value=lookup][data-scan-head-open-with-value=open]" do
        assert_select ".head-window .head-shutter", text: /Tap to open the scanner/
        assert_select "ol.head-tape[aria-label='Last scan']"
        assert_select "button.head-trigger", text: /SCAN/
      end
      assert_select "form[action=?] input[name=code][aria-label='Type a code']", "#{o}/scan"
    end
    assert_select "input[name=code][autofocus]", false, "a phone's keyboard would cover the scanner (a computer focuses it from script)"
    assert_select "button[data-scanner-mode-param]", false, "no full-screen scanner to open from here"
    assert_equal "1", response.headers["X-Offline-Cacheable"], "kept on the device, to look codes up offline"

    # The same page, whatever the address: the device keeps one copy of it.
    get "#{o}/scan", params: { open: 1 }
    assert_select ".device[data-scan-head-open-with-value=open]"
    assert_equal "1", response.headers["X-Offline-Cacheable"]

    # With a message on it, it isn't kept.
    get "#{o}/scan", params: { code: "NOPE-1" }
    assert_select "[role=alert]", text: /We don't recognize\s+NOPE-1/
    assert_nil response.headers["X-Offline-Cacheable"]
    get "#{o}/scan", params: { code: "GLOVE-1" }
    assert_redirected_to "#{o}/items/#{@gloves.id}"
  end

  test "the device keeps the Scan page with the other screens it can open offline" do
    get "#{o}/"
    screens = JSON.parse(css_select("[data-controller=offline-sync]").first["data-offline-sync-screens-value"])
    assert_includes screens, "#{o}/scan"
  end

  test "the tab bar's Scan button knows where the Scan page is, with its camera opening" do
    get "#{o}/"
    assert_select "body[data-scanner-page-url-value=?]", "#{o}/scan?open=1"
    assert_select "nav[aria-label=Primary] button[data-action='scanner#open']:not([data-scanner-mode-param])[aria-label='Scan a barcode']"
  end

  test "a lookup says what the tape shows: on hand, SKU, where most of it is and in how many places, and its picture" do
    bin = create_location(@org, name: "Bin", parent: @shelf)
    van = create_location(@org, name: "Van")
    stock!(@gloves, bin, 9, actor: @owner)
    stock!(@gloves, van, 3, actor: @owner)
    @gloves.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "gloves.png", content_type: "image/png")

    post "#{o}/scan", params: { code: "GLOVE-1", mode: "lookup" }, as: :json
    item = response.parsed_body
    assert_equal "found", item["status"]
    assert_equal "#{o}/items/#{@gloves.id}", item["next_url"]
    assert_equal "Gloves", item.dig("item", "name")
    assert_equal "12 ea", item.dig("item", "on_hand")
    assert_equal "GLV-9", item.dig("item", "sku")
    assert_equal "Shelf › Bin", item.dig("item", "where"), "the place with the most"
    assert_equal 2, item.dig("item", "places")
    assert_match %r{\A#{o}/files/}, item.dig("item", "photo_url")

    # Someone kept to some places sees only theirs.
    driver = add_member(@org, create_user, "member", locations: [ van ])
    sign_in driver.user
    post "#{o}/scan", params: { code: "GLV-9", mode: "lookup" }, as: :json
    assert_equal "Van", response.parsed_body.dig("item", "where")
    assert_equal 1, response.parsed_body.dig("item", "places")

    # The other modes go straight to their form, so they don't look any of it up.
    post "#{o}/scan", params: { code: "GLOVE-1", mode: "adjust" }, as: :json
    assert_not response.parsed_body["item"].key?("on_hand")

    # An unknown code offers a new item with it, to people who can add them.
    post "#{o}/scan", params: { code: "NOPE-1", mode: "lookup" }, as: :json
    assert_equal [ "unknown", "#{o}/items/new?barcode=NOPE-1" ], response.parsed_body.values_at("status", "next_url")
  end

  test "a serial number says which unit and how it is; a place's label is a place" do
    drill = create_item(@org, name: "Drill", serialized: true)
    unit = drill.item_units.create!(organization: @org, serial_number: "DR-77", status: "in_stock", location: @shelf)
    post "#{o}/scan", params: { code: "dr-77", mode: "lookup" }, as: :json
    body = response.parsed_body
    assert_equal [ "found", "unit" ], [ body["status"], body["kind"] ]
    assert_equal "Drill", body.dig("item", "name")
    assert_equal({ "id" => unit.id, "serial_number" => "DR-77", "status" => "in_stock", "status_label" => unit.status_label, "where" => "Shelf" }, body["unit"])

    post "#{o}/scan", params: { code: @shelf.code, mode: "lookup" }, as: :json
    assert_equal({ "id" => @shelf.id, "name" => "Shelf", "url" => "#{o}/locations/#{@shelf.id}" }, response.parsed_body["location"])
  end

  # The iPhone app's Scan tab (build 33 on) and the home-screen shortcut open it with ?open=1.
  test "/go/scan?open=1 opens the Scan page with its camera opening; /go/scan as before" do
    get "/go/scan", params: { open: 1 }
    assert_redirected_to "#{o}/scan?open=1"
    get "/go/scan"
    assert_redirected_to "#{o}/scan"
  end

  test "in the iPhone app the page has the app's scanner head to use" do
    get "#{o}/scan", headers: NEW_APP
    assert_select "body.native"
    assert_select "[data-controller~='bridge--scan-head']"
    assert_select ".device[data-controller=scan-head][data-scan-head-mode-value=lookup]"
  end

  # The path configuration every app build fetches: build 33's Scan tab pushes the page onto the tab it's on, so the
  # Scan tab stays in view to pull the trigger; older builds' hand-off (/go/scan) stays a modal.
  test "the path configuration pushes the Scan tab's page and keeps the older hand-off a modal" do
    get "/configurations/ios_v1.json"
    rules = response.parsed_body["rules"]
    properties = ->(path) { rules.select { |rule| rule["patterns"].any? { |pattern| Regexp.new(pattern).match?(path) } }.reduce({}) { |all, rule| all.merge(rule["properties"]) } }
    assert_equal({ "context" => "default", "pull_to_refresh_enabled" => false }, properties.("/go/scan?open=1"))
    assert_equal({ "context" => "default", "pull_to_refresh_enabled" => false }, properties.("#{o}/scan?open=1"))
    assert_equal "modal", properties.("/go/scan")["context"]
    bundled = JSON.parse(Rails.root.join("native/ios/Magpie/Resources/path-configuration.json").read)
    assert_equal rules, bundled["rules"], "the app's bundled copy matches the server's"
  end
end
