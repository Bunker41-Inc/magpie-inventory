require "application_system_test_case"

# The scanner head everywhere a screen scans (ADR-083), in place of the full-screen scanner: a barcode box's scan
# button, a count's list, and the codes that don't come through a head's window (a hand scanner's, an older app's
# full-screen scanner's), which show on the head on screen, or go to the Scan page where there isn't one. The camera is
# a stand-in for the iPhone app's (the scan-head contract, as in scan_page_test.rb); the browser's own camera, a photo
# and the flashlight are in camera_scanning_test.rb.
class ScannerEverywhereTest < ApplicationSystemTestCase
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
    @org.units.create!(name: "Each", abbreviation: "ea", decimal_places: 0)
    @shelf = create_location(@org, name: "Shelf")
    @gloves = create_item(@org, name: "Gloves", sku: "GLV-9")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    @tape = create_item(@org, name: "Tape")
    @tape.item_barcodes.create!(organization: @org, value: "TAPE-1")
    stock!(@gloves, @shelf, 12, actor: @owner)
    stock!(@tape, @shelf, 5, actor: @owner)
    sign_in_as @user
  end

  teardown { reset_viewport }

  # ---- a barcode box ----------------------------------------------------------------------------------------------

  test "a barcode box's scan button opens a scanner head under it; one press reads one code into the box and puts it away" do
    visit in_org(@org, "/items/#{@gloves.id}")
    assert_no_selector ".head-trigger", visible: true # put away until it's wanted
    page.execute_script(FAKE_APP)
    page.execute_script("document.querySelector('input[aria-label=\"Barcode value\"]').addEventListener('change', () => window.changed = true)")
    find("button[aria-label='Scan barcode'][aria-expanded='false']").click
    assert_selector "[data-scan='open'][data-scan-native][data-scan-head-mode-value='capture']"
    assert_selector "button[aria-label='Scan barcode'][aria-expanded='true']"

    # Nothing in view: amber, and it stays out for another go.
    scan nil
    assert_selector "[data-scan='unknown']"
    assert_text "Nothing read. Hold the red line across the barcode"
    assert_selector ".head-trigger", visible: true

    scan "BOX-77"
    assert_field with: "BOX-77", wait: 5
    assert page.evaluate_script("window.changed"), "as typing it and leaving the box would"
    assert_equal "value", page.evaluate_script("document.activeElement.name"), "the box it went into"
    assert_no_selector ".head-trigger", visible: true, wait: 5
    assert_includes page.evaluate_script("window.__sent"), [ "close" ], "the camera let go"
    find("#item_barcode_form input[type=submit]").click
    assert_selector "li", text: "BOX-77"
    assert_equal %w[BOX-77 GLOVE-1], @gloves.item_barcodes.pluck(:value).sort
  end

  test "the new item form's Barcode fills in from its scanner head; an older app's full-screen scanner does too" do
    visit in_org(@org, "/items/new")
    page.execute_script(FAKE_APP)
    find("button[aria-label='Scan barcode']").click
    assert_selector "[data-scan='open'][data-scan-native]"
    scan "NEW-1"
    assert_field "Barcode", with: "NEW-1", wait: 5
    assert_no_selector ".head-trigger", visible: true, wait: 5
    # Pressed again while it's out, the button puts it away.
    find("button[aria-label='Scan barcode']").click
    assert_selector "[data-scan='open']"
    find("button[aria-label='Scan barcode']").click
    assert_no_selector ".head-trigger", visible: true

    visit in_org(@org, "/items/new")
    page.execute_script(OLD_APP)
    find("button[aria-label='Scan barcode']").click
    assert_equal({ "mode" => "capture", "continuous" => false }, page.evaluate_script("window.nativeScan"))
    assert_no_selector ".head-trigger", visible: true # nothing to show here while the app's scanner is up
    page.execute_script("window.dispatchEvent(new CustomEvent('scanner:external', { detail: { code: 'NEW-2', symbology: 'code_128', mode: 'capture' } }))")
    assert_field "Barcode", with: "NEW-2", wait: 5
  end

  test "on a phone the barcode box's scanner opens clear of the form's pinned buttons and the tab bar" do
    viewport(390, 844)
    visit in_org(@org, "/items/new")
    page.execute_script(FAKE_APP)
    find("button[aria-label='Scan barcode']").click
    assert_selector "[data-scan='open']"
    clear = <<~JS
      (() => {
        const buttons = document.querySelector("form .sticky").getBoundingClientRect().top
        const box = document.querySelector("[data-controller~='capture-scanner']").getBoundingClientRect()
        return box.top >= 0 && document.querySelector("[data-capture-scanner-target='scanner'] .head-trigger").getBoundingClientRect().bottom <= buttons
      })()
    JS
    assert(Timeout.timeout(3) { sleep 0.1 until page.evaluate_script(clear); true }, "SCAN is above the form's buttons")
  end

  test "offline, the item form's barcode box has the same scanner head, and its code joins the barcodes" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/items/new])
    go_offline
    page.execute_script("location.assign('#{in_org(@org, "/items/new")}')")
    assert_selector "h1", text: "Add item"
    page.execute_script(FAKE_APP)
    within("form") { click_on "Scan" }
    assert_selector "[data-scan='open'][data-scan-native]"
    scan "CB-001"
    assert_selector "li", text: "CB-001", wait: 5
    assert_no_selector ".head-trigger", visible: true
  end

  # ---- a count's list -----------------------------------------------------------------------------------------------

  test "a count's list has a scanner head at the top: each press counts, the list jumps to the line, the tape says so" do
    count = start_count
    open_list(count)
    tape_line = count.lines.find_by!(item: @tape)
    assert_selector "[data-role='list-scanner'] [data-scan='closed']"
    assert_no_selector ".count-tape", visible: true

    find("summary", text: "Have barcodes? Scan them").click
    click_on "Scan to count"
    assert_selector "[data-role='list-scanner'] [data-scan='open'][data-scan-native]"

    scan_list "TAPE-1"
    assert_selector "[data-line-id='#{tape_line.id}'].count-line-scanned", wait: 5
    assert_equal "1", find("[data-line-id='#{tape_line.id}'] input[data-count-session-target='input']").value
    within("[data-role='list-scanner']") { assert_selector ".head-tape-row", text: "Tape"; assert_selector ".head-tape-state[data-state='saved']", wait: 5 }
    Timeout.timeout(5) { sleep 0.05 until tape_line.reload.counted_quantity == 1 }

    # A code that isn't in the count: amber, and kept to name later, as on the counter.
    scan_list "NEVER-SEEN"
    assert_selector "[data-role='list-scanner'] [data-scan='unknown']", wait: 5
    assert_selector "[data-role='list-scanner'] .head-tape-state[data-state='new']"

    # A hand scanner's code counts too, on the same tape.
    hand_scan "GLOVE-1"
    within("[data-role='list-scanner']") { assert_selector ".head-tape-row", text: "Gloves", wait: 5 }
    Timeout.timeout(5) { sleep 0.05 until count.lines.find_by!(item: @gloves).reload.counted_quantity == 1 }
  end

  test "on a phone the list's scanner stays in view above the tab bar as it opens and reads, with the scanned line under it" do
    (1..30).each { |n| stock!(create_item(@org, name: format("Bolt %02d", n)), @shelf, 4, actor: @owner) }
    viewport(390, 700) # a shorter phone: the scanner's shut window is in view, its open one wouldn't be
    count = start_count
    open_list(count)
    find("summary", text: "Have barcodes? Scan them").click
    click_on "Scan to count"
    assert_selector "[data-role='list-scanner'] [data-scan='open']"
    clear = <<~JS
      (() => {
        const top = document.querySelector("nav[aria-label='Primary']:has([aria-label='Scan a barcode'])").getBoundingClientRect().top
        const head = document.querySelector("[data-role='list-scanner']").getBoundingClientRect()
        const row = arguments[0] && document.querySelector(`[data-count-session-target~='row'][data-line-id='${arguments[0]}']`)?.getBoundingClientRect()
        return head.top >= 0 && document.querySelector("[data-role='list-scanner'] .head-trigger").getBoundingClientRect().bottom <= top &&
          (!row || (row.top >= head.bottom && row.bottom <= top))
      })()
    JS
    assert(Timeout.timeout(3) { sleep 0.1 until page.evaluate_script(clear, nil); true }, "SCAN is above the tab bar")

    line = count.lines.find_by!(item: @tape)
    scan_list "TAPE-1"
    assert_selector "[data-line-id='#{line.id}'].count-line-scanned", wait: 5
    assert(Timeout.timeout(3) { sleep 0.1 until page.evaluate_script(clear, line.id); true }, "the line is between the scanner and the tab bar")

    # The first scan, of a code that isn't in the count, has no line to go to: SCAN stays above the tab bar as the tape
    # appears under the window.
    open_list(count)
    find("summary", text: "Have barcodes? Scan them").click
    click_on "Scan to count"
    assert_selector "[data-role='list-scanner'] [data-scan='open']"
    assert(Timeout.timeout(3) { sleep 0.1 until page.evaluate_script(clear, nil); true }, "SCAN is above the tab bar")
    scan_list "NEVER-SEEN"
    assert_selector "[data-role='list-scanner'] .head-tape-state[data-state='new']", wait: 5
    assert(Timeout.timeout(3) { sleep 0.1 until page.evaluate_script(clear, nil); true }, "SCAN is still above the tab bar")
  end

  test "the tab bar's Scan button presses the head in view: the list's on the list, the counter's one at a time" do
    viewport(390, 844)
    count = start_count
    open_list(count)
    tab_bar_scan
    assert_selector "[data-role='list-scanner'] [data-scan='open']"
    page.execute_script("window.__code = 'TAPE-1'")
    tab_bar_scan
    within("[data-role='list-scanner']") { assert_selector ".head-tape-row", text: "Tape", wait: 5 }

    wait_for_scrolling_to_stop # the list glides to the line scanned
    click_on "One at a time"
    assert_selector "button[aria-pressed='true']", text: "One at a time"
    assert_selector "[data-role='tally-item'] [data-scan='closed']"
    tab_bar_scan
    assert_selector "[data-role='tally-item'] [data-scan='open']"
    assert_selector "[data-role='list-scanner'] [data-scan='closed']", visible: :all # put away with the list
    page.execute_script("window.__code = 'GLOVE-1'")
    tab_bar_scan
    assert_selector "h2", text: "Gloves", wait: 5
  end

  test "an empty count's Scan the first item opens the list's scanner head" do
    empty = create_location(@org, name: "Empty bin")
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "locations", location_ids: [ empty.id ]).tap(&:save).count
    visit in_org(@org, "/counts/#{count.id}")
    click_on "One at a time"
    page.execute_script(FAKE_APP)
    click_on "Scan the first item"
    assert_selector "[data-role='list-scanner'] [data-scan='open'][data-scan-native]"
    scan_list "GLOVE-1"
    within("[data-role='list-scanner']") { assert_selector ".head-tape-state", text: /new code|saved/i, wait: 5 }
  end

  test "offline, the list's scanner head counts on the device and jumps to the line" do
    count = start_count
    visit in_org(@org, "/counts")
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("!!navigator.serviceWorker?.controller") }
    find("a[href$='/counts/#{count.id}']", match: :first).click
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    Timeout.timeout(10) do
      sleep 0.1 until page.evaluate_async_script(<<~JS, "#{@user.id}:#{@org.slug}", "count:#{count.id}")
        const [scope, key, done] = arguments
        import("lib/kv").then(({ KV }) => new KV(scope).get(key)).then(snapshot => done(!!snapshot?.lines), () => done(false))
      JS
    end
    go_offline
    page.execute_script("location.reload()")
    assert_text "No signal. I'm keeping what you record on this device"
    click_on "List" if page.has_button?("List", wait: 0)
    assert_selector "[data-role='list-scanner'] [data-scan='closed']"
    page.execute_script(FAKE_APP)
    tape_line = count.lines.find_by!(item: @tape)
    find("[data-role='list-scanner'] .head-shutter").click
    scan_list "TAPE-1"
    assert_selector "[data-line-id='#{tape_line.id}'].count-line-scanned", wait: 5
    within("[data-role='list-scanner']") { assert_selector ".head-tape-state[data-state='device']", text: /on phone/i, wait: 5 }
    assert_selector "[data-count-session-target='sync']", text: "1 item waiting to send"
  end

  # ---- a hand scanner's and an older app's codes ------------------------------------------------------------------

  test "a hand scanner's code shows on the stock screen's tape: an item is chosen, a code that's nothing is amber there" do
    visit in_org(@org, "/adjustments/new")
    assert_selector "[data-scan='closed'] .head-shutter"
    hand_scan "NOPE-1"
    within(".inline-tape") do
      assert_text "We don't recognize NOPE-1", wait: 5
      assert_link "Create an item with this barcode"
    end
    assert_current_path in_org(@org, "/adjustments/new")

    hand_scan "GLOVE-1"
    within(".inline-tape") { assert_text "Gloves", wait: 5 }
    assert_current_path in_org(@org, "/adjustments/new?item_id=#{@gloves.id}"), wait: 5
  end

  test "an older app's full-screen scanner's code shows on the stock screen's tape too" do
    visit in_org(@org, "/use")
    assert_selector "[data-scan='closed'] .head-shutter"
    page.execute_script(OLD_APP)
    find(".head-trigger").click
    assert_equal({ "mode" => "use", "continuous" => false }, page.evaluate_script("window.nativeScan"))
    page.execute_script("window.dispatchEvent(new CustomEvent('scanner:external', { detail: { code: 'NOPE-9', symbology: 'code_128', mode: 'use' } }))")
    within(".inline-tape") { assert_text "We don't recognize NOPE-9", wait: 5 }
    assert_current_path in_org(@org, "/use")
  end

  test "with no scanner head for it, a code opens what it is, and one that's nothing goes to the Scan page with it" do
    visit in_org(@org, "/")
    hand_scan "GLOVE-1"
    assert_current_path in_org(@org, "/items/#{@gloves.id}"), wait: 5

    hand_scan "NOPE-2" # the item page's barcode box isn't for a hand scanner with nothing focused
    assert_current_path in_org(@org, "/scan"), wait: 5
    within(".lookup-tape") do
      assert_text "We don't recognize NOPE-2", wait: 5
      assert_link "Create an item with this barcode", href: in_org(@org, "/items/new?barcode=NOPE-2")
    end
  end

  test "offline, a code with no scanner head for it goes to the Scan page, which finds it on the device" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/scan]) # the Scan page is kept with the other screens
    go_offline
    hand_scan "TAPE-1"
    assert_current_path in_org(@org, "/scan"), wait: 5
    within(".lookup-tape") { assert_text "Tape", wait: 5; assert_text "on this device" }
  end

  # ---- how they look ----------------------------------------------------------------------------------------------

  test "the barcode box's and the count list's scanner heads pass axe in light and dark, and fit 320px" do
    count = start_count
    screens = { "/items/#{@gloves.id}" => "button[aria-label='Scan barcode']", "/counts/#{count.id}" => "[data-role='list-scanner'] .head-shutter" }
    look = lambda do |where|
      screens.each do |path, opener|
        visit in_org(@org, path)
        page.execute_script(FAKE_APP)
        find(opener).click
        assert_selector "[data-scan='open']"
        assert_accessible "#{path}, scanner open, #{where}"
        assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "#{path}: no sideways scrolling"
      end
    end
    look.("light")
    @user.update!(preferences: @user.preferences.merge("theme" => "dark"))
    look.("dark")
    viewport(320, 800)
    look.("dark at 320px")
  end

  private

  def start_count
    Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
  end

  def open_list(count)
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved", visible: :all
    click_on "List" if page.has_button?("List", wait: 0) && !page.has_css?("button[aria-pressed='true']", text: "List", wait: 0)
    assert_selector "[data-role='list-scanner'] [data-scan='closed'] .head-shutter"
    page.execute_script(FAKE_APP)
  end

  # Presses SCAN with the stand-in camera pointed at `code` (nil: nothing in view).
  def scan(code)
    page.execute_script("window.__code = #{code.to_json}")
    find(".head-trigger").click
  end

  # The list's scanner glides into view as it opens (count-session#keepListHeadInView), and the list to the line after
  # each scan, so SCAN is pressed once the page is still.
  def scan_list(code)
    page.execute_script("window.__code = #{code.to_json}")
    wait_for_scrolling_to_stop
    find("[data-role='list-scanner'] .head-trigger").click
  end

  def tab_bar_scan = find("nav[aria-label='Primary'] button[aria-label='Scan a barcode']").click

  # A scan on the list scrolls smoothly to its line (count-session#scrollToLine). A click while the page is still
  # moving can land beside its button, as a tap would, so wait for it to come to rest first.
  def wait_for_scrolling_to_stop
    Timeout.timeout(3) do
      last = nil
      until (now = page.evaluate_script("window.scrollY")) == last
        last = now
        sleep 0.1
      end
    end
  end

  # A USB scanner: a fast burst of keys ending in Enter, with nothing focused.
  def hand_scan(code)
    page.execute_script("document.activeElement.blur()")
    page.execute_script(<<~JS)
      for (const ch of #{code.to_json}) document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    JS
  end
end
