require "application_system_test_case"

# The scanner head built into the screens whose scans fill them in (ADR-082): choosing the item on the stock screens
# (Update stock, Move stock, Check out, Add what came in, Use stock, Log waste) and receiving serial numbers. One press
# of SCAN reads one code; the screen answers on the tape under the window and the light waits for it. The camera is a
# stand-in for the iPhone app's (the scan-head contract, as in scan_page_test.rb); the browser's own camera reads a
# real label in camera_scanning_test.rb.
class InlineScannersTest < ApplicationSystemTestCase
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

  # An app build without the scan-head component: only the full-screen scanner.
  OLD_APP = "window.MagpieNative = { scan: (options) => { window.nativeScan = options } }".freeze

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[checkouts purchasing serials])
    @shelf = create_location(@org, name: "Shelf")
    @gloves = create_item(@org, name: "Gloves", sku: "GLV-9")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    stock!(@gloves, @shelf, 12, actor: @owner)
    sign_in_as @user
  end

  teardown { reset_viewport }

  # ---- choosing the item ----------------------------------------------------------------------------------------------

  test "Update stock's scanner head: closed until opened, one press chooses the item, a code that's nothing stays ready" do
    open_screen "/adjustments/new"
    assert_empty page.evaluate_script("window.__sent"), "the camera doesn't open on arrival"
    assert_no_selector ".inline-tape", visible: true # nothing on the tape yet, so it's put away
    assert_selector "input[name=q][placeholder='Name, part number or barcode']" # the search stays as it was

    find(".head-trigger").click # SCAN, closed: opens the camera, as the counter's and the Scan page's do
    assert_selector "[data-scan='open'][data-scan-native]"
    assert_selector ".inline-tape", text: /scan an item to choose it/i
    rect = page.evaluate_script("window.__sent[0][1]")
    assert_operator rect["width"], :>, 100, "the app is told where the window is"

    # A code that's nothing: amber, an item can be made with it, and the scanner stays ready for the next.
    scan "NOPE-1"
    assert_selector "[data-scan='unknown']", wait: 5
    within(".inline-tape") do
      assert_text "We don't recognize NOPE-1"
      assert_link "Create an item with this barcode", href: in_org(@org, "/items/new?barcode=NOPE-1")
    end
    assert_selector "[data-scan='open']" # the flash is over, the camera still open
    assert_current_path in_org(@org, "/adjustments/new")
    assert_no_selector "dialog[open]" # not the full-screen scanner

    # Nothing in view: the pull gives up and says what to do.
    scan nil
    assert_text "Nothing read. Hold the red line across the barcode"

    # An item: green with its name, then Update stock for it.
    scan "GLOVE-1"
    assert_selector "[data-scan='read']", wait: 5
    assert_selector ".inline-tape", text: "Gloves"
    assert_current_path in_org(@org, "/adjustments/new?item_id=#{@gloves.id}"), wait: 5
    assert_field "Quantity"
  end

  test "a place's label starts Update stock and Move stock there, and the tape says which; Check out chooses the item" do
    open_screen "/adjustments/new"
    open_head
    scan @shelf.code
    assert_current_path in_org(@org, "/adjustments/new?location_id=#{@shelf.id}"), wait: 5
    within(".inline-tape") { assert_text "Shelf"; assert_text "Starting here: now the item" } # on the tape, camera closed
    assert_selector "input[type=hidden][name=location_id][value='#{@shelf.id}']", visible: :all

    open_screen "/transfers/new"
    open_head
    scan @shelf.code
    assert_current_path in_org(@org, "/transfers/new?from_location_id=#{@shelf.id}"), wait: 5
    within(".inline-tape") { assert_text "Shelf"; assert_text "Moving from here" }
    page.execute_script(FAKE_APP)
    open_head
    scan "GLOVE-1"
    assert_current_path in_org(@org, "/transfers/new?item_id=#{@gloves.id}"), wait: 5

    open_screen "/checkouts/new"
    open_head
    scan "GLOVE-1"
    assert_selector ".inline-tape", text: "Gloves", wait: 5
    assert_current_path in_org(@org, "/checkouts/new?item_id=#{@gloves.id}"), wait: 5

    # Add what came in carries on as a delivery.
    open_screen "/adjustments/new?change=add&return_to=deliveries"
    assert_selector "[data-scan-head-mode-value='deliver']"
    open_head
    scan "GLOVE-1"
    assert_current_path in_org(@org, "/adjustments/new?change=add&item_id=#{@gloves.id}&return_to=deliveries"), wait: 5
  end

  test "Use stock and Log waste choose the item with SCAN; a place's label there says it's a place" do
    open_screen "/use"
    assert_selector "h2", text: "What did you use?"
    open_head
    scan @shelf.code
    assert_selector "[data-scan='unknown']", wait: 5
    within(".inline-tape") { assert_text "Shelf"; assert_text "That's a place. Scan the item's barcode." }
    assert_current_path in_org(@org, "/use")
    scan "GLOVE-1"
    assert_current_path in_org(@org, "/use?item_id=#{@gloves.id}"), wait: 5
    assert_field "How much? (ea)"

    open_screen "/waste"
    open_head
    scan "GLOVE-1"
    assert_selector ".inline-tape", text: "Gloves", wait: 5
    assert_current_path in_org(@org, "/waste?item_id=#{@gloves.id}"), wait: 5
    assert_field "How many? (ea)"
  end

  test "the tab bar's Scan button, and the app's Scan tab, press SCAN on these screens" do
    viewport(390, 844)
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: FAKE_APP)
    visit in_org(@org, "/waste")
    tab_bar_scan
    assert_selector "[data-scan='open'][data-scan-native]", wait: 5
    assert_no_selector "dialog[open]" # not the full-screen scanner
    page.execute_script("window.__code = 'GLOVE-1'")
    tab_bar_scan
    assert_current_path in_org(@org, "/waste?item_id=#{@gloves.id}"), wait: 5

    # What the app's Scan tab runs (SceneDelegate#presentScanner).
    visit in_org(@org, "/adjustments/new")
    assert_selector "[data-scan='closed'] .head-shutter"
    page.execute_script("window.__code = 'GLOVE-1'")
    assert page.evaluate_script("window.MagpieScanHeadPull?.() === true")
    assert_selector "[data-scan='open']", wait: 5
    assert page.evaluate_script("window.MagpieScanHeadPull?.() === true")
    assert_current_path in_org(@org, "/adjustments/new?item_id=#{@gloves.id}"), wait: 5
  ensure
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end

  test "an older app's full-screen scanner opens in the screen's mode, and its code chooses the item as before" do
    visit in_org(@org, "/waste")
    assert_selector "[data-scan='closed'] .head-shutter"
    page.execute_script(OLD_APP)
    find(".head-trigger").click
    assert_equal({ "mode" => "waste", "continuous" => false }, page.evaluate_script("window.nativeScan"))
    assert_selector "[data-scan='closed']" # the page's own camera stays shut

    # As the bridge hands a one-code scan over.
    page.execute_script("window.dispatchEvent(new CustomEvent('scanner:external', { detail: { code: 'GLOVE-1', symbology: 'code_128', mode: 'waste' } }))")
    assert_current_path in_org(@org, "/waste?item_id=#{@gloves.id}"), wait: 5

    visit in_org(@org, "/transfers/new")
    assert_selector "[data-scan='closed'] .head-shutter"
    page.execute_script(OLD_APP)
    find(".head-shutter").click
    assert_equal({ "mode" => "move", "continuous" => false }, page.evaluate_script("window.nativeScan"))
  end

  test "a hand scanner still chooses the item as before" do
    open_screen "/adjustments/new"
    hand_scan "GLOVE-1"
    assert_current_path in_org(@org, "/adjustments/new?item_id=#{@gloves.id}"), wait: 5
  end

  test "offline, the scanner head chooses the item on the device; a code that isn't there leaves it ready" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves], screens: %w[/adjustments/new /use])
    go_offline

    page.execute_script("location.assign('#{in_org(@org, "/adjustments/new")}')")
    assert_selector "body[data-offline-copy]"
    assert_text "No connection: what you save here is kept on this device"
    assert_selector "[data-scan-head-mode-value='choose'][data-scan='closed']"
    assert_field "Find an item" # the device's search stays
    page.execute_script(FAKE_APP)
    open_head

    scan "NOPE-1"
    assert_selector "[data-scan='unknown']", wait: 5
    within(".inline-tape") { assert_text "NOPE-1"; assert_text "No item with this code is on this device." }
    assert_selector "[data-scan='open']"

    scan "GLOVE-1"
    assert_selector ".inline-tape", text: "Gloves"
    assert_selector "p", text: "Gloves", wait: 5 # the form for it, drawn on the device
    assert_field "Quantity"
    assert_no_selector "[data-scan-head-mode-value='choose']"
  end

  # ---- receiving serial numbers ---------------------------------------------------------------------------------------

  test "receiving: one scanner head; each press adds a serial number to the line chosen, and the tape says which" do
    po, turbo_line, pump_line = order_with_serials
    open_screen "/purchase_orders/#{po.id}/receipts/new"
    assert_selector ".inline-scanner", count: 1
    within(".inline-tape") { assert_text(/choose scan beside an item to scan its serial numbers/i) } # shown with the camera shut

    open_head
    scan "T-100" # no line chosen yet
    assert_selector "[data-scan='unknown']", wait: 5
    within(".inline-tape") { assert_text "T-100 wasn't added"; assert_text "Choose Scan beside the item it belongs to" }
    assert_equal "", find("textarea#serials_#{turbo_line.id}").value

    scan_line "Turbo"
    within(".inline-tape") { assert_text "Turbo"; assert_text "Scans go here · 0 of 2 entered" }
    scan "T-100"
    assert_selector "[data-scan='read']", wait: 5
    within(".inline-tape") { assert_text "T-100"; assert_text "Added to Turbo · 1 of 2 entered" }
    assert_equal "T-100", find("textarea#serials_#{turbo_line.id}").value
    assert_equal "1", find("input[aria-label='Arrived quantity of Turbo']").value

    scan "t-100" # the same unit again
    assert_selector "[data-scan='unknown']", wait: 5
    within(".inline-tape") { assert_text "t-100 is already in the list"; assert_text "Turbo · 1 of 2 entered" }
    scan "T-101"
    within(".inline-tape") { assert_text "Added to Turbo · 2 of 2 entered" }
    assert_selector "[data-scan='open']" # the camera stays open between presses
    assert_equal "T-100\nT-101", find("textarea#serials_#{turbo_line.id}").value

    # A click in another box sends the scans there.
    find("textarea#serials_#{pump_line.id}").click
    within(".inline-tape") { assert_text "Pump"; assert_text "Scans go here" }
    scan "P-500"
    within(".inline-tape") { assert_text "Added to Pump · 1 of 1 entered" }
    assert_equal "P-500", find("textarea#serials_#{pump_line.id}").value

    click_on "Add to stock"
    assert_text "Received into Shop"
    assert_equal %w[T-100 T-101], @turbo.item_units.in_stock.order(:serial_number).pluck(:serial_number)
    assert_equal %w[P-500], @pump.item_units.in_stock.pluck(:serial_number)
  end

  test "receiving: a line's Scan button opens the camera; the only serial-numbered line takes scans from the start" do
    po, turbo_line, = order_with_serials
    open_screen "/purchase_orders/#{po.id}/receipts/new"
    scan_line "Turbo"
    assert_selector "[data-scan='open'][data-scan-native]", wait: 5
    scan "T-200"
    within(".inline-tape") { assert_text "Added to Turbo · 1 of 2 entered" }
    assert_equal "T-200", find("textarea#serials_#{turbo_line.id}").value

    # The tab bar's Scan button presses SCAN here too.
    viewport(390, 844)
    tab_bar_scan
    assert_selector ".inline-tape", text: "T-200 is already in the list", wait: 5

    single = order_with_serials(only_turbo: true).first
    open_screen "/purchase_orders/#{single.id}/receipts/new"
    within(".inline-tape") { assert_text "Turbo"; assert_text "Scans go here · 0 of 2 entered" }
  end

  test "receiving in an older app opens its full-screen scanner, continuous, and its codes go to the line chosen" do
    po, _turbo_line, pump_line = order_with_serials
    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new")
    assert_selector "[data-scan='closed'] .head-shutter"
    page.execute_script(OLD_APP)
    scan_line "Pump"
    assert_equal({ "mode" => "receive", "continuous" => true }, page.evaluate_script("window.nativeScan"))
    assert_selector "[data-scan='closed']"

    # As the bridge hands each code over while it keeps scanning.
    page.execute_script("window.dispatchEvent(new CustomEvent('scanner:scanned', { detail: { code: 'P-9', symbology: 'code_128', mode: 'receive' } }))")
    assert_equal "P-9", find("textarea#serials_#{pump_line.id}").value
    within(".inline-tape") { assert_text "Added to Pump · 1 of 1 entered" }
  end

  test "receiving with no connection: SCAN still fills in the serial numbers, and the receipt waits on the device" do
    po, turbo_line, = order_with_serials
    open_screen "/purchase_orders/#{po.id}/receipts/new"
    go_offline
    scan_line "Turbo"
    assert_selector "[data-scan='open']", wait: 5
    scan "T-300"
    within(".inline-tape") { assert_text "Added to Turbo · 1 of 2 entered" }
    scan "T-301"
    within(".inline-tape") { assert_text "Added to Turbo · 2 of 2 entered" }
    assert_equal "T-300\nT-301", find("textarea#serials_#{turbo_line.id}").value
    click_on "Add to stock"
    assert_text(/saved on this device|waiting to send/i, wait: 5)
  end

  # ---- how they look ------------------------------------------------------------------------------------------------

  test "the screens with a scanner head pass axe in light and dark, fit 320px, and keep the search close on a phone" do
    po, = order_with_serials
    viewport(390, 844)
    open_screen "/adjustments/new"
    assert_operator page.evaluate_script("document.querySelector('input[name=q]').getBoundingClientRect().top"), :<, 400, "the search box stays in reach"
    open_head
    scan "NOPE-1"
    assert_selector ".inline-tape", text: "NOPE-1", wait: 5
    assert_accessible "Update stock with its scanner head, light"

    open_screen "/purchase_orders/#{po.id}/receipts/new"
    scan_line "Turbo"
    scan "T-100"
    assert_selector ".inline-tape", text: "Added to Turbo", wait: 5
    assert_accessible "receiving with its scanner head, light"

    @user.update!(preferences: @user.preferences.merge("theme" => "dark"))
    viewport(320, 800)
    [ "/waste", "/use", "/transfers/new", "/checkouts/new", "/purchase_orders/#{po.id}/receipts/new" ].each do |path|
      open_screen path
      open_head
      scan "NOPE-2"
      assert_selector "[data-scan='unknown']", wait: 5
      assert_accessible "#{path}, dark at 320px"
      assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "#{path}: no sideways scrolling"
    end
  end

  private

  # A screen with its scanner head connected and the stand-in camera in place.
  def open_screen(path)
    visit in_org(@org, path)
    assert_selector "[data-scan='closed'] .head-shutter"
    page.execute_script(FAKE_APP)
  end

  def open_head
    find(".head-shutter").click
    assert_selector "[data-scan='open']"
  end

  # Presses SCAN with the stand-in camera pointed at `code` (nil: nothing in view).
  def scan(code)
    page.execute_script("window.__code = #{code.to_json}")
    find(".head-trigger").click
  end

  def tab_bar_scan = find("nav[aria-label='Primary'] button[aria-label='Scan a barcode']").click

  # A line's Scan button, beside its Serial numbers box.
  def scan_line(name) = find("button[aria-label='Scan serial numbers of #{name}']").click

  # A USB scanner: a fast burst of keys ending in Enter, with nothing focused.
  def hand_scan(code)
    page.execute_script("document.activeElement.blur()")
    page.execute_script(<<~JS)
      for (const ch of #{code.to_json}) document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    JS
  end

  # An order on its way with two serial-numbered lines and one without (or only the Turbo line).
  def order_with_serials(only_turbo: false)
    @shop ||= create_location(@org, name: "Shop")
    @turbo ||= create_item(@org, name: "Turbo", serialized: true)
    @pump ||= create_item(@org, name: "Pump", serialized: true)
    @oil ||= create_item(@org, name: "Oil")
    po = @org.purchase_orders.create!(vendor: @org.vendors.find_or_create_by!(name: "Acme"), ship_to_location: @shop)
    turbo_line = po.lines.create!(organization: @org, item: @turbo, quantity_ordered: 2, unit_cost: 900)
    pump_line = po.lines.create!(organization: @org, item: @pump, quantity_ordered: 1, unit_cost: 300) unless only_turbo
    po.lines.create!(organization: @org, item: @oil, quantity_ordered: 4, unit_cost: 10)
    Purchasing::Workflow.submit!(po:, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po:, actor: @owner)
    [ po, turbo_line, pump_line ]
  end
end
