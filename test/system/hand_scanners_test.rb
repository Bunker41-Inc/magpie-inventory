require "application_system_test_case"

# Hand scanners that type like a keyboard, USB or Bluetooth (ADR-091): told from typing by speed and ending, taken as the
# page's scan wherever the cursor isn't in a box that takes text, and never put into a number box. These are the
# browser's side; docs/HAND_SCANNERS.md lists what has to be tried on real scanners and devices.
class HandScannersTest < ApplicationSystemTestCase
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @gloves = create_item(@org, name: "Gloves")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    @hats = create_item(@org, name: "Hats")
    @hats.item_barcodes.create!(organization: @org, value: "0123456789012")
    [ @gloves, @hats ].each { |item| stock!(item, @shelf, 10, actor: @owner) }
    sign_in_as @user
  end

  test "a scan with nothing focused counts, ending in Enter or Tab, with leading zeros and symbols kept" do
    odd = create_item(@org, name: "Odd code")
    odd.item_barcodes.create!(organization: @org, value: "00/7-A$1")
    near = create_item(@org, name: "Nearly the same code")
    near.item_barcodes.create!(organization: @org, value: "7-A$1")
    [ odd, near ].each { |item| stock!(item, @shelf, 4, actor: @owner) }
    count = open_count

    hand_scan "00/7-A$1"
    hand_scan "00/7-A$1", ending: "Tab"
    Timeout.timeout(5) { sleep 0.05 until line(count, odd).reload.counted_quantity == 2 }
    assert_nil line(count, near).reload.counted_quantity
    # The / in the code didn't jump to Search, and Tab didn't move the cursor on.
    assert_current_path in_org(@org, "/counts/#{count.id}")
    assert_equal "BODY", page.evaluate_script("document.activeElement.tagName")

    # The scanners on screen now say they're ready for it.
    assert_selector ".hand-ready", text: "Ready for your hand scanner"
  end

  test "five quick scans of one code count five; one scan sent twice counts once" do
    count = open_count
    5.times { hand_scan "GLOVE-1", gap: 1 }
    Timeout.timeout(5) { sleep 0.05 until line(count, @gloves).reload.counted_quantity == 5 }

    send_scan "GLOVE-1", id: "scan-a"
    send_scan "GLOVE-1", id: "scan-a"
    send_scan "GLOVE-1", id: "scan-b"
    Timeout.timeout(5) { sleep 0.05 until line(count, @gloves).reload.counted_quantity == 7 }
    sleep 0.5
    assert_equal 7, line(count, @gloves).reload.counted_quantity
  end

  test "typing a code by hand isn't a scan, and nor is holding a key down" do
    count = open_count
    hand_scan "GLOVE-1", gap: 120
    page.execute_script(<<~JS)
      for (let i = 0; i < 6; i++) document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "1", repeat: i > 0, bubbles: true }))
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }))
    JS
    sleep 1
    assert_nil line(count, @gloves).reload.counted_quantity
    assert_equal 0, count.reload.unknown_scans.count
  end

  test "with the cursor in a count's quantity box, a scan counts the scanned item and the box keeps its number" do
    count = open_count
    gloves = find("input[aria-label^='Counted quantity of Gloves']")
    gloves.fill_in with: "3"
    gloves.send_keys(:enter) # saves, and puts the cursor in the next line's box, Hats
    assert_equal "Counted quantity of Hats", page.evaluate_script("document.activeElement.getAttribute('aria-label')")&.slice(/Counted quantity of Hats/)

    scanner_types "0123456789012" # the Hats barcode, into the Hats box
    Timeout.timeout(5) { sleep 0.05 until line(count, @hats).reload.counted_quantity == 1 }
    assert_equal 3, line(count, @gloves).reload.counted_quantity
    assert_equal "1", find("input[aria-label^='Counted quantity of Hats']").value
    sleep 1.5 # the box's own save after typing stops (count-session#commitSoon) has nothing new to send
    assert_equal 1, line(count, @hats).reload.counted_quantity
  end

  # The safety net for a scanner too slow to be taken for one: what it types reaches the box, and Enter saves.
  test "a barcode typed into a quantity box isn't saved as the count; it can be counted as a scan instead" do
    count = open_count
    hats = find("input[aria-label^='Counted quantity of Hats']")
    slowly hats, "0123456789012"
    hats.send_keys(:enter)

    assert_selector "[role='alert'][data-role='barcode-question']", text: "0123456789012 is the barcode of Hats, so it wasn't saved as the count."
    assert_no_button "Save it as the count" # over the most a count can be, so it can't be one
    assert_equal "", hats.value
    sleep 1.5 # nor by the box's own save after typing stops
    assert_nil line(count, @hats).reload.counted_quantity

    click_on "Count it as a scan"
    Timeout.timeout(5) { sleep 0.05 until line(count, @hats).reload.counted_quantity == 1 }
    assert_no_selector "[data-role='barcode-question']"
  end

  test "a short code that could be a count is saved when that's what it is; other big numbers aren't asked about" do
    @gloves.item_barcodes.create!(organization: @org, value: "4011")
    count = open_count
    gloves = find("input[aria-label^='Counted quantity of Gloves']")
    slowly gloves, "250000" # typed at scanner speed, it would be a scan
    gloves.send_keys(:enter)
    Timeout.timeout(5) { sleep 0.05 until line(count, @gloves).reload.counted_quantity == 250_000 }
    assert_no_selector "[data-role='barcode-question']"

    hats = find("input[aria-label^='Counted quantity of Hats']")
    slowly hats, "4011"
    hats.send_keys(:enter)
    assert_selector "[data-role='barcode-question']", text: "4011 is the barcode of Gloves, so it wasn't saved as the count."
    assert_equal "", hats.value
    click_on "Save it as the count"
    Timeout.timeout(5) { sleep 0.05 until line(count, @hats).reload.counted_quantity == 4011 }
    assert_equal "4011", hats.value
    assert_no_selector "[data-role='barcode-question']"

    slowly hats, "0042", clear: true
    hats.send_keys(:enter)
    assert_selector "[data-role='barcode-question']", text: "0042 looks like a barcode, not a count, so it wasn't saved."
    assert_equal "4011", hats.value
  end

  test "one at a time, a barcode typed as the number is asked about too" do
    count = open_count
    click_on "One at a time"
    assert_selector "[data-role='tally-item'] [data-role='name']", text: "Gloves"
    find("button[aria-label='Type a number']").click
    slowly find("input#tally-typed"), "0123456789012"
    find("input#tally-typed").send_keys(:enter)

    assert_selector "[data-role='barcode-question']", text: "0123456789012 is the barcode of Hats"
    assert_nil line(count, @gloves).reload.counted_quantity
    click_on "Count it as a scan"
    Timeout.timeout(5) { sleep 0.05 until line(count, @hats).reload.counted_quantity == 1 }
    assert_nil line(count, @gloves).reload.counted_quantity
  end

  test "an Android keyboard's Unidentified keys with the text about to go in are read too" do
    count = open_count
    find("input[aria-label^='Counted quantity of Hats']").click
    page.execute_script(<<~JS)
      const box = document.activeElement
      for (const ch of "GLOVE-1") {
        box.dispatchEvent(new KeyboardEvent("keydown", { key: "Unidentified", keyCode: 229, bubbles: true }))
        box.dispatchEvent(new InputEvent("beforeinput", { inputType: "insertText", data: ch, bubbles: true, cancelable: true }))
      }
      box.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true, cancelable: true }))
    JS
    Timeout.timeout(5) { sleep 0.05 until line(count, @gloves).reload.counted_quantity == 1 }
    assert_nil line(count, @hats).reload.counted_quantity
  end

  test "with the cursor in a box that takes text, the scanner types into it" do
    count = open_count
    hand_scan "GLOVE-1" # once, so the ready line shows
    assert_selector ".hand-ready", text: "Ready for your hand scanner"
    search = find("input[type='search']", match: :first)
    search.click
    assert_selector ".hand-ready", text: "Your hand scanner types into the box"
    scanner_types "GLOVE-1"
    assert_equal "GLOVE-1", search.value
    sleep 0.5
    assert_equal 1, line(count, @gloves).reload.counted_quantity # only the first scan
  end

  test "a code that isn't anything is kept on the count to be named" do
    count = open_count
    hand_scan "NOPE-9"
    Timeout.timeout(5) { sleep 0.05 until count.reload.unknown_scans.count == 1 }
    assert_text "NOPE-9"
  end

  test "a number box on a page that takes no scans keeps its number and says what was scanned" do
    visit in_org(@org, "/items/new")
    fill_in "Name", with: "Rope"
    find_field("Quantity").click
    scanner_types "0123456789012"
    assert_text "Scanned 0123456789012. That box takes a number, so the code wasn't put in it."
    assert_equal "", find_field("Quantity").value
    assert_current_path in_org(@org, "/items/new")
    assert_nil @org.items.find_by(name: "Rope")
  end

  test "a scan doesn't leave a form with changes that aren't saved; with none, it opens what it finds" do
    visit in_org(@org, "/items/new")
    fill_in "Name", with: "Rope"
    page.execute_script("document.activeElement.blur()")
    hand_scan "GLOVE-1"
    assert_text "Scanned GLOVE-1. Save this form first, or click in a box to type the code into it."
    assert_current_path in_org(@org, "/items/new")

    visit in_org(@org, "/items")
    hand_scan "GLOVE-1"
    assert_current_path in_org(@org, "/items/#{@gloves.id}")
  end

  test "after going to another page and back, one scan still counts once" do
    count = open_count
    click_on "Items", match: :first
    assert_current_path in_org(@org, "/items")
    page.go_back
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    hand_scan "GLOVE-1"
    Timeout.timeout(5) { sleep 0.05 until line(count, @gloves).reload.counted_quantity }
    sleep 0.5
    assert_equal 1, line(count, @gloves).reload.counted_quantity
  end

  test "this device's settings: a slower scanner, a prefix and suffix taken off, and codes that end with a pause" do
    count = open_count
    hand_scan "GLOVE-1", gap: 60 # slower than the usual 45 ms: read as typing
    sleep 0.5
    assert_nil line(count, @gloves).reload.counted_quantity

    page.execute_script(%(localStorage.setItem("magpie:hand-scanner", JSON.stringify({ ending: "pause", prefix: "]C1", suffix: "#", gap: 90 }))))
    page.refresh
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    hand_scan "]C1GLOVE-1#", ending: nil, gap: 60
    Timeout.timeout(5) { sleep 0.05 until line(count, @gloves).reload.counted_quantity == 1 }
    assert_equal 0, count.reload.unknown_scans.count
  ensure
    page.execute_script(%(localStorage.removeItem("magpie:hand-scanner")))
  end

  test "the scanner test on Your account says what came in, and the settings are kept on the device" do
    visit "/account"
    test_box = find_field("Test your scanner")
    test_box.click
    scanner_types "0042-X"
    assert_text "Read as a scan: “0042-X”, 6 characters"
    assert_text "This scanner works with Magpie."

    test_box.click
    "GLOVE-1".each_char { |char| test_box.send_keys(char); sleep 0.12 }
    test_box.send_keys(:enter)
    assert_text "slower than 45 ms, so it reads as typing"

    select "Tab", from: "Each code ends with"
    fill_in "Shortest code", with: "6"
    click_on "Save scanner settings"
    assert_text "Saved on this device."
    assert_equal({ "ending" => "tab", "prefix" => "", "suffix" => "", "gap" => 45, "shortest" => 6 },
                 JSON.parse(page.evaluate_script(%(localStorage.getItem("magpie:hand-scanner")))))
    test_box.click
    scanner_types "0042-X"
    assert_text "ended with Enter, but this device expects Tab"

    click_on "Use the usual settings"
    assert_text "Back to the usual settings."
    assert_nil page.evaluate_script(%(localStorage.getItem("magpie:hand-scanner")))
  end

  private

  def open_count
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    count
  end

  def line(count, item) = count.lines.find_by!(item: item)

  # A keyboard-mode scanner as the page hears it: a key going down on whatever has focus for each character, a few
  # milliseconds apart, then Enter (or Tab, or nothing).
  def hand_scan(code, ending: "Enter", gap: 4)
    page.evaluate_async_script(<<~JS, code, ending, gap)
      const [code, ending, gap, done] = arguments
      const press = key => (document.activeElement || document.body).dispatchEvent(new KeyboardEvent("keydown", { key, bubbles: true, cancelable: true }))
      ;(async () => {
        for (const char of code) { press(char); await new Promise(resolve => setTimeout(resolve, gap)) }
        if (ending) press(ending)
        await new Promise(resolve => setTimeout(resolve, 20))
        done()
      })()
    JS
  end

  # Real keys from the browser, as fast as it sends them, so the characters land in the box with the cursor.
  def scanner_types(code)
    page.driver.browser.action.send_keys(code).send_keys(:enter).perform
  end

  # Real keys, one at a time and slower than a scanner: a person, or a scanner too slow to be taken for one.
  def slowly(box, text, clear: false)
    box.click
    box.send_keys([ :command, "a" ], :backspace) if clear
    text.each_char { |char| box.send_keys(char); sleep 0.07 }
  end

  # A scan from any source, the way a native adapter hands one in (lib/scan_events).
  def send_scan(code, id:)
    page.execute_script(<<~JS, code, id)
      window.dispatchEvent(new CustomEvent("scanner:external", { detail: { code: arguments[0], source: "test", mode: "count", id: arguments[1] } }))
    JS
  end
end
