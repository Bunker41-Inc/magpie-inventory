require "application_system_test_case"

# Camera scanning on the web and in the PWA. Chrome's fake camera shows a
# Code 128 label for MAG-4417 (test/fixtures/files/camera/barcode.y4m, drawn
# with Barcodes::Code128 and converted with ffmpeg -pix_fmt yuv420p).
class CameraScanningTest < ApplicationSystemTestCase
  CAMERA_FEED = Rails.root.join("test/fixtures/files/camera/barcode.y4m").to_s

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ], options: { name: :camera_chrome } do |options|
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--use-fake-ui-for-media-stream")
    options.add_argument("--use-fake-device-for-media-stream")
    options.add_argument("--use-file-for-fake-video-capture=#{CAMERA_FEED}")
  end

  # iPhone Safari has no BarcodeDetector, so it scans with ZXing, and a camera
  # stream can report a size of 0×0 for a moment after it starts playing.
  LIKE_IPHONE_SAFARI = <<~JS
    (() => {
      delete window.BarcodeDetector
      const media = HTMLMediaElement.prototype
      const source = Object.getOwnPropertyDescriptor(media, "srcObject")
      Object.defineProperty(media, "srcObject", {
        configurable: true,
        get() { return source.get.call(this) },
        set(value) { this.attachedAt = performance.now(); source.set.call(this, value) }
      })
      for (const key of ["videoWidth", "videoHeight"]) {
        const size = Object.getOwnPropertyDescriptor(HTMLVideoElement.prototype, key)
        Object.defineProperty(HTMLVideoElement.prototype, key, {
          configurable: true,
          get() { return performance.now() - (this.attachedAt || 0) < 1000 ? 0 : size.get.call(this) }
        })
      }
    })()
  JS

  setup do
    @org, @user, = setup_org
    @item = create_item(@org, name: "Gloves", sku: "MAG-4417")
    sign_in_as @user
  end

  def like_an_iphone = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: LIKE_IPHONE_SAFARI)

  # The full-screen sheet, from a scan button that fills in a box: the new item form's Barcode, where the label is
  # written into the box. (The lookup buttons open the Scan page, ADR-081; the stock screens and receiving have a
  # scanner head of their own, ADR-082.)
  def open_scanner
    visit in_org(@org, "/items/new")
    find("button[aria-label='Scan barcode']").click
  end

  def assert_label_filled_in
    assert_field "Barcode", with: "MAG-4417", wait: 10
    assert_no_selector "dialog[open]" # one code, and the sheet closes
  end

  def camera_permission(state)
    page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: "navigator.permissions.query = async () => ({ state: #{state.to_json} })")
  end

  # Notes whether the camera preview's video element is ever swapped for another (window outlives Turbo's visits).
  def open_scanner_watching_preview
    visit in_org(@org, "/items/new")
    execute_script(<<~JS)
      window.previewReplaced = false
      new MutationObserver(records => {
        if (records.some(r => [...r.removedNodes].some(n => n.dataset?.scannerTarget === "video"))) window.previewReplaced = true
      }).observe(document.body, { subtree: true, childList: true })
    JS
    find("button[aria-label='Scan barcode']").click
  end

  def camera_on? = evaluate_script("!!document.querySelector('[data-scanner-target=video]').srcObject?.active")
  def camera_on_in_the_window? = evaluate_script("!!document.querySelector('.head-video').srcObject?.active")

  def switch_apps(away:)
    execute_script(<<~JS)
      Object.defineProperty(document, "hidden", { configurable: true, get: () => #{away} })
      document.dispatchEvent(new Event("visibilitychange"))
    JS
  end

  test "on an iPhone, the preview stays live and the label fills in the barcode box" do
    like_an_iphone
    open_scanner

    assert_label_filled_in
  end

  # The installed web app on an iPhone can leave the first preview black after camera access is allowed, while the
  # camera keeps running. Chrome can't show that, but it can show the stream moving to a fresh video element after
  # asking, and only then, with scanning carrying on.
  test "after asking for the camera, the preview starts again on a fresh video element and still scans" do
    like_an_iphone
    camera_permission "prompt"
    open_scanner_watching_preview

    assert_label_filled_in
    assert evaluate_script("window.previewReplaced"), "a new video element for the stream"
  end

  test "with camera access already allowed, the preview isn't started again" do
    camera_permission "granted"
    open_scanner_watching_preview

    assert_label_filled_in
    assert_not evaluate_script("window.previewReplaced")
  end

  test "with the browser's own barcode detector, where it has one, the label fills in the barcode box" do
    open_scanner

    assert_label_filled_in
  end

  # A native scanner's code on any other page (the Android app's Scan tab, a scan button in an older iPhone app): the
  # web scanner looks it up and opens it. On the Scan page it's shown there instead (scan_page_test.rb).
  test "a code from the native scanner opens the item; an unknown one offers to scan again natively" do
    visit in_org(@org, "/search")
    assert_selector "body[data-scanner-ready]"
    execute_script("window.MagpieNative = { scan: (options) => { window.nativeScan = options } }")
    hand_off = ->(code) { execute_script("window.dispatchEvent(new CustomEvent('scanner:external', { detail: { code: '#{code}', symbology: 'code_128', mode: 'lookup' } }))") }

    hand_off.("NOPE-1")
    assert_text "We don't recognize NOPE-1"
    assert_no_selector "[data-scanner-target=preview]", visible: true # no camera box without a camera
    click_on "Scan again"
    assert_no_selector "dialog[open]"
    assert_equal({ "mode" => "lookup", "continuous" => false }, evaluate_script("window.nativeScan"))

    hand_off.("MAG-4417")
    assert_current_path in_org(@org, "/items/#{@item.id}"), wait: 10
  end

  # The Scan page (ADR-081) on a phone, in the browser: the tab bar's Scan button opens it with the camera playing in
  # its window, and SCAN reads the label and says what it is, staying on the page for the next one.
  test "the tab bar's Scan button opens the Scan page's camera; SCAN reads the label and shows what it is" do
    viewport(390, 844)
    visit in_org(@org, "/")
    find("nav[aria-label='Primary'] button[aria-label='Scan a barcode']").click
    assert_current_path in_org(@org, "/scan?open=1")
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    assert camera_on_in_the_window?

    find(".head-trigger").click
    within(".lookup-tape") { assert_link "Gloves", href: in_org(@org, "/items/#{@item.id}"), wait: 10 }
    assert_current_path in_org(@org, "/scan?open=1")

    # The tab bar's button now pulls the trigger: the same label again.
    find("nav[aria-label='Primary'] button[aria-label='Scan a barcode']").click
    within(".lookup-earlier") { assert_text "Gloves", wait: 10 }
    assert_no_selector "dialog[open]"

    # Its × lets go of the camera.
    find(".head-close").click
    assert_selector "[data-scan='closed']"
    assert_not camera_on_in_the_window?
  ensure
    reset_viewport
  end

  # Scan to count, on a count's list, keeps the sheet's camera running between codes.
  test "leaving the app releases the camera; coming back turns it on again" do
    like_an_iphone
    count = count_with_the_item
    visit in_org(@org, "/counts/#{count.id}")
    find("summary", text: "Have barcodes? Scan them").click
    click_on "Scan to count"
    Timeout.timeout(10) { sleep 0.1 until camera_on? }
    Timeout.timeout(10) { sleep 0.1 until count.lines.sole.reload.counted_quantity.to_i.positive? }

    switch_apps(away: true)
    assert_not camera_on?, "the camera is released while the app is in the background"
    counted = count.lines.sole.reload.counted_quantity.to_i

    switch_apps(away: false)
    Timeout.timeout(10) { sleep 0.1 until camera_on? }
    Timeout.timeout(10) { sleep 0.1 until count.lines.sole.reload.counted_quantity.to_i > counted } # and still scans
  end

  # The scanner head built into Update stock (ADR-082) in a browser: the camera plays in its window, and one press of
  # SCAN reads the label and chooses the item.
  test "Update stock's scanner head reads the label with the browser's camera and chooses the item" do
    assert_chosen_with_the_scanner_head
  end

  test "on an iPhone, Update stock's scanner head reads the label with ZXing" do
    like_an_iphone
    assert_chosen_with_the_scanner_head
  end

  test "receiving, the scanner head reads a serial number with the browser's camera" do
    @org.update!(features: @org.features | %w[purchasing serials])
    @item.update!(serialized: true, sku: nil)
    shop = create_location(@org, name: "Shop")
    po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Acme"), ship_to_location: shop)
    line = po.lines.create!(organization: @org, item: @item, quantity_ordered: 2, unit_cost: 9)
    owner = @org.memberships.joins(:role).find_by!(roles: { key: "owner" })
    Purchasing::Workflow.submit!(po:, actor: owner)
    Purchasing::Workflow.mark_ordered!(po:, actor: owner)
    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new")
    find("button[aria-label='Scan serial numbers of Gloves']").click
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    assert camera_on_in_the_window?
    find(".head-trigger").click
    within(".inline-tape") { assert_text "Added to Gloves · 1 of 2 entered", wait: 10 }
    assert_equal "MAG-4417", find("textarea#serials_#{line.id}").value
    assert camera_on_in_the_window?, "the camera stays open for the next one"
  end

  # The counter's scanner head (ADR-070) in a browser: the camera plays in the counter's window, and one press of SCAN
  # reads the label and counts it. Its canvas once took the name Stimulus keeps a controller's context under, which
  # broke every press after the first frame was read.
  test "counting one at a time, the counter's scanner reads the label with the browser's camera" do
    assert_counted_with_the_counter
  end

  test "counting one at a time on an iPhone, the counter's scanner reads the label with ZXing" do
    like_an_iphone
    assert_counted_with_the_counter
  end

  private

  def count_with_the_item
    shelf = create_location(@org, name: "Shelf")
    owner = @org.memberships.joins(:role).find_by!(roles: { key: "owner" })
    stock!(@item, shelf, 4, actor: owner)
    Counts::Create.new(organization: @org, actor: owner, scope_kind: "everything").tap(&:save).count
  end

  def assert_chosen_with_the_scanner_head
    visit in_org(@org, "/adjustments/new")
    find("[data-scan='closed'] .head-shutter").click
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    assert camera_on_in_the_window?
    find(".head-trigger").click
    assert_current_path in_org(@org, "/adjustments/new?item_id=#{@item.id}"), wait: 10
    assert_text "Gloves"
    assert_no_selector "dialog[open]"
  end

  def assert_counted_with_the_counter
    count = count_with_the_item
    visit in_org(@org, "/counts/#{count.id}")
    click_on "One at a time"
    find("[data-scan='closed'] .head-shutter").click
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    assert_selector ".head-video", visible: :all
    find(".head-trigger").click
    assert_selector ".head-tape-state[data-state='saved']", wait: 10
    assert_equal 1, count.lines.sole.reload.counted_quantity
  end
end
