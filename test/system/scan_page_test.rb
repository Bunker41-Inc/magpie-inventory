require "application_system_test_case"

# The Scan page (ADR-081): the counter's scanner head (ADR-070) on its own, to see what a code is. One pull of SCAN reads
# one code, the tape under the window says what it is, and the scanner stays ready for the next. The camera here is a
# stand-in for the iPhone app's (the scan-head contract, as in count_scan_head_test.rb), or the app itself through the
# bridge; the browser's own camera reads a real label in camera_scanning_test.rb.
class ScanPageSystemTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork
  include OfflineDevice

  FAKE_APP = <<~JS
    window.MagpieNative = window.MagpieNative || {};
    window.__sent = [];
    window.MagpieNative.scanHead = {
      open(rect, handler) { window.__head = handler; window.__sent.push(["open", rect]); setTimeout(() => handler({ event: "ready" }), 0) },
      move(rect) { window.__sent.push(["move", rect]) },
      close() { window.__sent.push(["close"]) },
      trigger() {
        window.__sent.push(["trigger"]);
        setTimeout(() => window.__code ? window.__head({ event: "read", code: window.__code, symbology: "code_128" }) : window.__head({ event: "miss" }), 30)
      }
    };
  JS

  # The iPhone app (build 33) as the page sees it: its user agent lists the scan-head component, and the bridge talks to
  # it once the page has loaded. Its camera answers each pull with window.__code.
  APP_USER_AGENT = "Magpie iOS/2.1.0; Hotwire Native iOS; Turbo Native iOS; bridge-components: [barcode-scanner haptics scan-head]".freeze
  APP_BRIDGE = <<~JS
    (() => {
      window.__sent = []
      const reply = (data) => setTimeout(() => window.HotwireNative.web.receive({ id: window.__open, component: "scan-head", event: "open", data }), 30)
      const adapter = {
        platform: "ios",
        supportedComponents: ["barcode-scanner", "haptics", "scan-head"],
        supportsComponent(component) { return this.supportedComponents.includes(component) },
        receive(message) {
          if (message.component !== "scan-head") return
          window.__sent.push(message.event)
          if (message.event === "open") { window.__open = message.id; reply({ event: "ready" }) }
          if (message.event === "trigger") reply(window.__code ? { event: "read", code: window.__code, symbology: "code_128" } : { event: "miss" })
        }
      }
      // A side button: the app tells the page it was pressed, and reads.
      window.__sideButton = () => { reply({ event: "pressed" }); adapter.receive({ component: "scan-head", event: "trigger" }) }
      const attach = () => window.HotwireNative?.web ? window.HotwireNative.web.setAdapter(adapter) : setTimeout(attach, 10)
      attach()
    })()
  JS

  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @gloves = create_item(@org, name: "Gloves", sku: "GLV-9")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    stock!(@gloves, @shelf, 12, actor: @owner)
    sign_in_as @user
  end

  teardown { reset_viewport }

  test "one pull reads one code and the tape says what it is; the scanner stays ready, and a result opens what it is" do
    open_scan_page
    page.execute_script(FAKE_APP)
    assert_selector ".lookup-idle", text: /what you scan shows here/i
    find(".head-shutter").click
    assert_selector "[data-scan='open'][data-scan-native]"

    scan "GLOVE-1"
    assert_selector "[data-scan='read']", wait: 5 # green
    within(".lookup-tape") do
      assert_link href: in_org(@org, "/items/#{@gloves.id}")
      assert_text "Gloves"
      assert_text "SKU GLV-9 · Shelf"
      assert_text "12 ea"
    end
    assert_selector "[aria-live='polite']", text: "Gloves. 12 ea on hand. SKU GLV-9 · Shelf", visible: :all
    assert_current_path in_org(@org, "/scan") # stays ready for the next
    assert_selector "[data-scan='open']" # the flash is over, the camera still open

    # A code that's nothing: amber, and an item can be made with it. The last one moves down.
    scan "NOPE-1"
    assert_selector "[data-scan='unknown']", wait: 5
    within(".lookup-tape") do
      assert_text "We don't recognize NOPE-1"
      assert_link "Create an item with this barcode", href: in_org(@org, "/items/new?barcode=NOPE-1")
    end
    within(".lookup-earlier") { assert_text "Gloves" }

    # A place's label is a place.
    scan @shelf.code
    within(".lookup-tape") { assert_text "Shelf"; assert_text "A place" }

    # Nothing in view: the pull gives up and says what to do.
    scan nil
    assert_text "Nothing read. Hold the red line across the barcode"

    # Only the three before the last are kept, under the scanner.
    scan "GLOVE-1"
    assert_selector ".lookup-tape", text: "Gloves", wait: 5
    assert_selector ".lookup-earlier .lookup-row", count: 3
    scan "NOPE-2"
    assert_selector ".lookup-tape", text: "We don't recognize NOPE-2", wait: 5
    assert_selector ".lookup-earlier .lookup-row", count: 3
    assert_selector ".lookup-earlier", text: "NOPE-1"
    scan "NOPE-3"
    assert_selector ".lookup-tape", text: "NOPE-3", wait: 5
    assert_selector ".lookup-earlier .lookup-row", count: 3
    assert_no_selector ".lookup-earlier", text: "NOPE-1"

    # Tapping a result opens it; coming back, the scans are still there.
    within(".lookup-earlier") { click_on "Gloves" }
    assert_selector "h1", text: "Gloves"
    page.go_back
    assert_selector ".lookup-tape", text: "NOPE-3"
    assert_selector ".lookup-earlier", text: "Gloves"
  end

  test "the tab bar's Scan button opens the Scan page with its camera on, then pulls its trigger" do
    viewport(390, 844)
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: FAKE_APP)
    visit in_org(@org, "/")
    find("nav[aria-label='Primary'] button[aria-label='Scan a barcode']").click
    assert_current_path in_org(@org, "/scan?open=1")
    assert_selector "[data-scan='open'][data-scan-native]", wait: 5 # straight away, behind no shutter

    page.execute_script("window.__code = 'GLOVE-1'")
    find("nav[aria-label='Primary'] button[aria-label='Scan a barcode']").click
    within(".lookup-tape") { assert_text "Gloves" }
    assert_no_selector "dialog[open]" # not the full-screen scanner
    assert_current_path in_org(@org, "/scan?open=1")
  ensure
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end

  test "Scan on Home opens the Scan page with its camera on too, and an older app's full-screen scanner as before" do
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: FAKE_APP)
    visit in_org(@org, "/")
    find("main button", text: "Scan", exact_text: true).click
    assert_current_path in_org(@org, "/scan?open=1")
    assert_selector "[data-scan='open'][data-scan-native]", wait: 5
    page.execute_script("window.__code = 'GLOVE-1'")
    find(".head-trigger").click
    within(".lookup-tape") { assert_text "Gloves" }
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"])
    script = nil

    # An app build without the scan-head component can't show the camera in the page: its own scanner, as before.
    visit in_org(@org, "/")
    page.execute_script("window.MagpieNative = { scan: (options) => { window.nativeScan = options } }")
    find("main button", text: "Scan", exact_text: true).click
    assert_equal "lookup", page.evaluate_script("window.nativeScan.mode")
    assert_current_path in_org(@org, "/")
  ensure
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end

  test "Search's and the item list's scan buttons open the Scan page too; a barcode box's scan button keeps the sheet" do
    viewport(1280, 900) # the item list's scan button sits with its filters on a wide screen
    visit in_org(@org, "/search")
    find("main button[aria-label='Scan']").click
    assert_current_path in_org(@org, "/scan?open=1")

    visit in_org(@org, "/items")
    find("main button[aria-label='Scan a barcode']").click
    assert_current_path in_org(@org, "/scan?open=1")

    # A scan that fills in a box (ADR-081); the stock screens and receiving have their own scanner head (ADR-082).
    visit in_org(@org, "/items/#{@gloves.id}")
    find("button[aria-label='Scan barcode']").click
    assert_selector "dialog[open]"
    assert_current_path in_org(@org, "/items/#{@gloves.id}")
  end

  test "in the iPhone app, ?open=1 opens the app's camera once its bridge is there; side buttons and the Scan tab pull the trigger" do
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: APP_BRIDGE)
    as_the_app do
      visit in_org(@org, "/scan?open=1")
      assert_selector "body.native"
      assert_selector "[data-scan='open'][data-scan-native]", wait: 5
      assert_equal "open", page.evaluate_script("window.__sent[0]"), "the app's camera, not the browser's"

      page.execute_script("window.__code = 'GLOVE-1'; window.__sideButton()")
      within(".lookup-tape") { assert_text "Gloves"; assert_text "12 ea" }

      # What the app's Scan tab runs (SceneDelegate#presentScanner).
      page.execute_script("window.__code = 'NOPE-1'")
      assert page.evaluate_script("window.MagpieScanHeadPull?.() === true")
      within(".lookup-tape") { assert_text "We don't recognize NOPE-1" }
      assert_includes page.evaluate_script("window.__sent"), "trigger"
    end
  ensure
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end

  # An app build without the scan-head component (the App Store's before build 33): its web view can't show the camera
  # in the page, so the scanner head opens its full-screen scanner, and the Scan tab hands its codes to this page.
  test "an older app's full-screen scanner looks codes up here, and what it hands over shows on the tape" do
    open_scan_page
    page.execute_script("window.MagpieNative = { scan: (options) => { window.nativeScan = options } }")
    find(".head-shutter").click
    assert_equal({ "mode" => "lookup", "continuous" => false }, page.evaluate_script("window.nativeScan"))
    assert_selector "[data-scan='closed']"

    # As the bridge (and native/ios ScanHandoff in those builds) hands a code over.
    page.execute_script("window.dispatchEvent(new CustomEvent('scanner:external', { detail: { code: 'GLOVE-1', symbology: 'code_128', mode: 'lookup' } }))")
    within(".lookup-tape") { assert_text "Gloves"; assert_text "12 ea" }
    assert_current_path in_org(@org, "/scan")
    assert_no_selector "dialog[open]"
  end

  test "a typed code and a hand scanner's show the same way; a computer puts the cursor in the box, a phone doesn't" do
    open_scan_page
    assert_equal "code", page.evaluate_script("document.activeElement.name"), "at a desk the box takes typing"

    fill_in "Type a code", with: "NOPE-1"
    click_on "Look up"
    within(".lookup-tape") { assert_text "We don't recognize NOPE-1" }
    assert_equal "", find_field("Type a code").value
    assert_current_path in_org(@org, "/scan")

    # A hand scanner with nothing focused: a fast burst of keys ending in Enter.
    page.execute_script("document.activeElement.blur()")
    page.execute_script(<<~JS)
      for (const ch of "GLOVE-1") document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    JS
    within(".lookup-tape") { assert_text "Gloves" }
    within(".lookup-earlier") { assert_text "NOPE-1" }

    # On a touch screen the keyboard would cover the scanner.
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    open_scan_page
    assert page.evaluate_script("matchMedia('(pointer: coarse)').matches"), "touch screen emulated"
    assert_not_equal "code", page.evaluate_script("document.activeElement.name")
  ensure
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "offline, the device's copy says what an item or place is; anything else needs a connection" do
    open_scan_page
    wait_for_device_copy(items: [ "Gloves" ], screens: [ "/scan" ])

    go_offline
    page.execute_script("location.assign('#{in_org(@org, "/scan")}')")
    assert_selector "body[data-offline-copy] .lookup-device"

    fill_in "Type a code", with: "GLOVE-1"
    click_on "Look up"
    within(".lookup-tape") do
      assert_text "Gloves"
      assert_text "SKU GLV-9 · Shelf · on this device"
      assert_text "12 ea"
    end
    fill_in "Type a code", with: @shelf.code
    click_on "Look up"
    within(".lookup-tape") { assert_text "Shelf"; assert_text "A place, on this device" }
    fill_in "Type a code", with: "NOPE-1"
    click_on "Look up"
    within(".lookup-tape") { assert_text "NOPE-1"; assert_text "Not on this device. You're offline, so it can't be looked up." }

    # The item it found opens from the device too.
    within(".lookup-earlier") { find("a", text: "Gloves").click }
    assert_selector "h1", text: "Gloves"
  end

  test "the Scan page with results passes axe in light and dark, and fits 320px" do
    open_scan_page
    fill_in "Type a code", with: "GLOVE-1"
    click_on "Look up"
    assert_selector ".lookup-tape", text: "Gloves"
    fill_in "Type a code", with: "NOPE-1"
    click_on "Look up"
    assert_selector ".lookup-tape", text: "NOPE-1"
    assert_accessible "the Scan page, light"

    @user.update!(preferences: @user.preferences.merge("theme" => "dark"))
    viewport(320, 800)
    open_scan_page
    page.execute_script(FAKE_APP)
    find(".head-shutter").click
    assert_selector "[data-scan='open']"
    scan "NOPE-1"
    assert_selector ".lookup-tape", text: "NOPE-1", wait: 5
    scan "GLOVE-1"
    assert_selector ".lookup-tape", text: "Gloves", wait: 5
    assert_accessible "the Scan page, dark at 320px"
    assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "no sideways scrolling"
  end

  private

  def open_scan_page
    visit in_org(@org, "/scan")
    assert_selector "[data-scan='closed'] .head-shutter" # the scanner head connected
  end

  # Pulls the trigger with the stand-in camera pointed at `code` (nil: nothing in view).
  def scan(code)
    page.execute_script("window.__code = #{code.to_json}")
    find(".head-trigger").click
  end

  # The service worker fetches pages with its own user agent, so the app's pages come straight from the server here.
  def as_the_app
    browser = page.driver.browser
    original = page.evaluate_script("navigator.userAgent")
    browser.execute_cdp("Network.enable")
    browser.execute_cdp("Network.setBypassServiceWorker", bypass: true)
    browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: APP_USER_AGENT)
    yield
  ensure
    browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: original) if original
    browser.execute_cdp("Network.setBypassServiceWorker", bypass: false)
  end
end
