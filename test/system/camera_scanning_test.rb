require "application_system_test_case"

# Camera scanning on the web, in the PWA and in the Android app's web view: the scanner heads (ADR-083). Chrome's fake
# camera shows a Code 128 label for MAG-4417 (test/fixtures/files/camera/barcode.y4m, drawn with Barcodes::Code128 and
# converted with ffmpeg -pix_fmt yuv420p); barcode.png is the same label as a picture, drawn with chunky_png.
class CameraScanningTest < ApplicationSystemTestCase
  CAMERA_FEED = Rails.root.join("test/fixtures/files/camera/barcode.y4m").to_s
  PHOTO = Rails.root.join("test/fixtures/files/camera/barcode.png").to_s # the same label, as a picture
  # An app build without the scan-head component: only the full-screen scanner (the Android app's, and older iPhone
  # builds').
  OLD_APP = "window.MagpieNative = { scan: (options) => { window.nativeScan = options } }".freeze
  ANDROID = "Hotwire Native Android; Turbo Native Android; bridge-components: [barcode-scanner haptics offline-queue]; " \
            "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.0.0 Mobile Safari/537.36 " \
            "Magpie Android/1.0".freeze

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

  # Scripts run before each page's own, taken off again after the test (the browser outlives it).
  def before_each_page(script)
    (@page_scripts ||= []) << page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: script)["identifier"]
  end

  teardown do
    (@page_scripts || []).each { |id| page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: id) }
  end

  def like_an_iphone = before_each_page(LIKE_IPHONE_SAFARI)

  # The item page's Add a barcode, filled in by one press of its scanner head's SCAN, focused for Add, and added.
  def add_a_barcode_by_scanning
    visit in_org(@org, "/items/#{@item.id}")
    find("button[aria-label='Scan barcode']").click
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    assert camera_on_in_the_window?
    find(".head-trigger").click
    assert_field with: "MAG-4417", wait: 10
    assert_equal "value", page.evaluate_script("document.activeElement.name"), "the box it went into, ready for Add"
    Timeout.timeout(5) { sleep 0.05 while camera_on_in_the_window? }
    assert_no_selector ".head-trigger", visible: true
    find("#item_barcode_form input[type=submit]").click
    assert_selector "li", text: "MAG-4417"
  end

  # A barcode box's scanner head (ADR-083): the new item form's Barcode, where the label is written into the box. Its
  # scan button opens the head under the box, camera on; one press of SCAN reads one code.
  def open_scanner
    visit in_org(@org, "/items/new")
    find("button[aria-label='Scan barcode']").click
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    find(".head-trigger").click
  end

  def assert_label_filled_in
    assert_field "Barcode", with: "MAG-4417", wait: 10
    assert_no_selector ".head-trigger", visible: true # one code, and the head is put away
  end

  def camera_permission(state)
    before_each_page("navigator.permissions.query = async () => ({ state: #{state.to_json} })")
  end

  # Notes whether the camera picture's video element is ever swapped for another (window outlives Turbo's visits).
  def open_scanner_watching_preview
    visit in_org(@org, "/items/new")
    execute_script(<<~JS)
      window.previewReplaced = false
      new MutationObserver(records => {
        if (records.some(r => [...r.removedNodes].some(n => n.dataset?.scanHeadTarget === "video"))) window.previewReplaced = true
      }).observe(document.body, { subtree: true, childList: true })
    JS
    find("button[aria-label='Scan barcode']").click
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    find(".head-trigger").click
  end

  def camera_on_in_the_window? = evaluate_script("[...document.querySelectorAll('.head-video')].some(video => video.srcObject?.active)")

  # The head's window grows as it opens and shrinks as it closes (250 ms), moving SCAN with it. A click while it moves
  # lands where SCAN was a moment ago, so wait for the window to settle first.
  def once_the_head_settles(head)
    Timeout.timeout(5) do
      sleep 0.05 until evaluate_script(%(document.querySelector("#{head} .head-window").getAnimations().length === 0))
    end
  end

  # This test has failed now and then on CI (2026-12-09, 2026-12-12): SCAN pressed after coming back left the head
  # closed, with no camera error. If it happens again, the failure says what the press reached, whether the head is
  # still the element it was, and whether the page had gone to the device's copy.
  def watch_the_press(head)
    execute_script(<<~JS)
      const head = document.querySelector("#{head} [data-controller~='scan-head']")
      head.watchedForTheTest = true
      window.pressedForTheTest = []
      document.addEventListener("pointerdown", event => window.pressedForTheTest.push(event.target.closest("button")?.className || event.target.tagName), { capture: true })
      window.headForTheTest = "#{head}"
    JS
  end

  def what_the_press_did
    evaluate_script(<<~JS)
      (() => {
        const head = document.querySelector(`${window.headForTheTest} [data-controller~='scan-head']`)
        return JSON.stringify({ pressed: window.pressedForTheTest, sameHead: !!head?.watchedForTheTest, scan: head?.dataset.scan,
                                offlineCopy: "offlineCopy" in document.body.dataset, said: head?.innerText.replace(/\\s+/g, " ").trim() })
      })()
    JS
  end

  def switch_apps(away:)
    execute_script(<<~JS)
      Object.defineProperty(document, "hidden", { configurable: true, get: () => #{away} })
      document.dispatchEvent(new Event("visibilitychange"))
    JS
  end

  test "on an iPhone, the picture stays live and the label fills in the barcode box" do
    like_an_iphone
    open_scanner

    assert_label_filled_in
  end

  # The installed web app on an iPhone can leave the first picture black after camera access is allowed, while the
  # camera keeps running. Chrome can't show that, but it can show the stream moving to a fresh video element after
  # asking, and only then, with reading carrying on.
  test "after asking for the camera, the picture starts again on a fresh video element and still reads" do
    like_an_iphone
    camera_permission "prompt"
    open_scanner_watching_preview

    assert_label_filled_in
    assert evaluate_script("window.previewReplaced"), "a new video element for the stream"
  end

  test "with camera access already allowed, the picture isn't started again" do
    camera_permission "granted"
    open_scanner_watching_preview

    assert_label_filled_in
    assert_not evaluate_script("window.previewReplaced")
  end

  test "with the browser's own barcode detector, where it has one, the label fills in the barcode box" do
    open_scanner

    assert_label_filled_in
  end

  # The item page's Add a barcode: its scan button once never filled the box in (it looked for the wrong box).
  test "on the item page, Scan barcode reads the label into Add a barcode" do
    add_a_barcode_by_scanning
  end

  # With no built-in detector (Chrome on Linux, Firefox), ZXing can read the code before the press of SCAN is over, and
  # the press then focused SCAN instead of the box.
  test "on the item page, a label read with ZXing leaves Add a barcode ready, not SCAN" do
    before_each_page("delete window.BarcodeDetector")
    add_a_barcode_by_scanning
  end

  # A native scanner's code on a page with no scanner head for it (the Android app's Scan tab, a Scan button in an older
  # iPhone app): what it is opens; anything else goes to the Scan page, which says what it is (scan_page_test.rb).
  test "a code from the native scanner opens the item; an unknown one is shown on the Scan page" do
    visit in_org(@org, "/search")
    assert_selector "body[data-scanner-ready]"
    hand_off = ->(code) { execute_script("window.dispatchEvent(new CustomEvent('scanner:external', { detail: { code: '#{code}', symbology: 'code_128', mode: 'lookup' } }))") }

    hand_off.("NOPE-1")
    assert_current_path in_org(@org, "/scan"), wait: 10
    within(".lookup-tape") { assert_text "We don't recognize NOPE-1" }

    visit in_org(@org, "/search")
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

    # Its × lets go of the camera.
    find(".head-close").click
    assert_selector "[data-scan='closed']"
    assert_not camera_on_in_the_window?
  ensure
    reset_viewport
  end

  # A count's list has a scanner head at its top (ADR-083): each press counts the label, and leaving the app lets go of
  # the camera; back in the app, a press of SCAN opens it again.
  test "counting on the list, the list's scanner reads the label; leaving the app releases the camera" do
    like_an_iphone
    count = count_with_the_item
    visit in_org(@org, "/counts/#{count.id}")
    find("summary", text: "Have barcodes? Scan them").click
    click_on "Scan to count"
    assert_selector "[data-role='list-scanner'] [data-scan='open']", wait: 10
    once_the_head_settles "[data-role='list-scanner']"
    find("[data-role='list-scanner'] .head-trigger").click
    Timeout.timeout(10) { sleep 0.1 until count.lines.sole.reload.counted_quantity.to_i.positive? }
    within("[data-role='list-scanner']") { assert_selector ".head-tape-state[data-state='saved']", wait: 10 }

    switch_apps(away: true)
    assert_not camera_on_in_the_window?, "the camera is released while the app is in the background"
    assert_selector "[data-role='list-scanner'] [data-scan='closed']"

    switch_apps(away: false)
    once_the_head_settles "[data-role='list-scanner']"
    watch_the_press "[data-role='list-scanner']"
    find("[data-role='list-scanner'] .head-trigger").click
    assert has_selector?("[data-role='list-scanner'] [data-scan='open']", wait: 10), -> { what_the_press_did }
    assert camera_on_in_the_window?
    once_the_head_settles "[data-role='list-scanner']"
    find("[data-role='list-scanner'] .head-trigger").click
    Timeout.timeout(10) { sleep 0.1 until count.lines.sole.reload.counted_quantity.to_i > 1 } # and still reads
  end

  # No camera (refused here): a photo of the label is read instead, the way the window is.
  test "with camera access refused, Scan from a photo reads a picture of the label and chooses the item" do
    before_each_page(%(navigator.mediaDevices.getUserMedia = () => Promise.reject(new DOMException("Permission denied", "NotAllowedError"))))
    visit in_org(@org, "/adjustments/new")
    find(".head-trigger").click
    assert_text "Camera access is blocked. Allow it in the browser's settings, scan a photo, or search for it below."
    assert_selector "[data-scan='closed']"
    find("input[type=file][data-scan-head-target='photo']", visible: :all).attach_file(PHOTO)
    assert_current_path in_org(@org, "/adjustments/new?item_id=#{@item.id}"), wait: 10
  end

  test "on an iPhone with the camera refused, a photo of the label is read with ZXing into the barcode box" do
    like_an_iphone
    before_each_page(%(navigator.mediaDevices.getUserMedia = () => Promise.reject(new DOMException("Permission denied", "NotAllowedError"))))
    visit in_org(@org, "/items/new")
    find("button[aria-label='Scan barcode']").click
    assert_button "Scan from a photo"
    find("input[type=file][data-scan-head-target='photo']", visible: :all).attach_file(PHOTO)
    assert_field "Barcode", with: "MAG-4417", wait: 10
    assert_no_button "Scan from a photo" # put away with the box filled in
  end

  # The camera's flashlight, where the browser can turn it on (Chrome's pretend camera has none, so it's said to).
  test "a camera with a flashlight gets a Flashlight button in the window, which turns it on and off" do
    before_each_page(<<~JS)
      const capabilities = MediaStreamTrack.prototype.getCapabilities
      MediaStreamTrack.prototype.getCapabilities = function () { return { ...capabilities.call(this), torch: true } }
      window.torchAsked = []
      MediaStreamTrack.prototype.applyConstraints = async function (constraints) { window.torchAsked.push(constraints.advanced[0].torch) }
    JS
    visit in_org(@org, "/adjustments/new")
    find(".head-trigger").click
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    find("button[aria-label='Flashlight'][aria-pressed='false']").click
    assert_selector "button[aria-label='Flashlight'][aria-pressed='true']"
    find("button[aria-label='Flashlight']").click
    assert_selector "button[aria-label='Flashlight'][aria-pressed='false']"
    assert_equal [ true, false ], evaluate_script("window.torchAsked")
  end

  test "a camera without a flashlight has no Flashlight button" do
    visit in_org(@org, "/adjustments/new")
    find(".head-trigger").click
    assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
    assert_no_selector "button[aria-label='Flashlight']", visible: true
  end

  # The Android app (no scan-head component): its web view plays the page's camera once the app allows it (ADR-083), so
  # the scanner head is the browser's there. A build that doesn't allow it refuses the camera, and the head opens the
  # app's full-screen scanner instead, from then on.
  test "in the Android app, the scanner head uses the web view's camera, and its Scan buttons the Scan page" do
    as_the_android_app do
      visit in_org(@org, "/adjustments/new")
      assert_selector "body.native" # the app's pages
      page.execute_script(OLD_APP)
      find(".head-trigger").click
      assert_selector "[data-scan='open']:not([data-scan-native])", wait: 10
      assert camera_on_in_the_window?
      find(".head-trigger").click
      assert_current_path in_org(@org, "/adjustments/new?item_id=#{@item.id}"), wait: 10
      assert_nil page.evaluate_script("window.nativeScan"), "not the app's full-screen scanner"

      visit in_org(@org, "/search")
      page.execute_script(OLD_APP)
      find("main button[aria-label='Scan']").click
      assert_current_path in_org(@org, "/scan?open=1")
    end
  end

  test "in an Android app that doesn't let the page have the camera, the head opens the app's full-screen scanner" do
    before_each_page(%(navigator.mediaDevices.getUserMedia = () => { window.askedForCamera = (window.askedForCamera || 0) + 1; return Promise.reject(new DOMException("Permission denied", "NotAllowedError")) }))
    as_the_android_app do
      visit in_org(@org, "/adjustments/new")
      page.execute_script(OLD_APP)
      find(".head-trigger").click
      Timeout.timeout(5) { sleep 0.05 until page.evaluate_script("window.nativeScan") }
      assert_equal({ "mode" => "adjust", "continuous" => false }, page.evaluate_script("window.nativeScan"))
      assert_selector "[data-scan='closed']"
      assert_no_text "Camera access is blocked"

      # From then on, straight to the app's scanner.
      page.execute_script("window.nativeScan = null; window.askedForCamera = 0")
      find(".head-trigger").click
      assert_equal "adjust", page.evaluate_script("window.nativeScan.mode")
      assert_equal 0, page.evaluate_script("window.askedForCamera")

      # The code it hands back chooses the item, as an older app's does.
      page.execute_script("window.dispatchEvent(new CustomEvent('scanner:external', { detail: { code: 'MAG-4417', symbology: 'code_128', mode: 'adjust' } }))")
      assert_current_path in_org(@org, "/adjustments/new?item_id=#{@item.id}"), wait: 10
    end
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

  # The service worker fetches pages with its own user agent, so the app's pages come straight from the server here.
  def as_the_android_app
    browser = page.driver.browser
    original = browser.execute_cdp("Browser.getVersion")["userAgent"]
    browser.execute_cdp("Network.enable")
    browser.execute_cdp("Network.setBypassServiceWorker", bypass: true)
    browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: ANDROID)
    yield
  ensure
    browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: original) if original
    browser.execute_cdp("Network.setBypassServiceWorker", bypass: false)
  end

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
