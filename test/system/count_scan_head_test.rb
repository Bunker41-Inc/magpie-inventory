require "application_system_test_case"

# The counter's scanner head (ADR-070): a camera window inside the hand tally clicker, read one code per pull of the
# trigger. The camera is the iPhone app's (scan-head bridge component); here a stand-in plays the app's part, so the
# page's side of the contract is what's tested: open, ready, trigger → read, miss, closed.
class CountScanHeadTest < ApplicationSystemTestCase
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

  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @gloves = create_item(@org, name: "Gloves")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    @tape = create_item(@org, name: "Tape")
    @tape.item_barcodes.create!(organization: @org, value: "TAPE-1")
    stock!(@gloves, @shelf, 10, actor: @owner)
    stock!(@tape, @shelf, 5, actor: @owner)
    sign_in_as @user
  end

  teardown { reset_viewport }

  test "one pull reads one code: it's counted and saved at once, the counter goes to its item, and Undo takes it back" do
    count = start_count
    open_counter(count)
    assert_selector "h2", text: "Gloves"
    assert_no_selector ".head-next" # Next beside SCAN only with the scanner open

    find(".head-shutter").click
    assert_selector "[data-scan='open'][data-scan-native]"
    assert_text "Every scan is saved as you go. Next only moves on to the next item to count."
    assert_selector ".head-next", text: "Next"
    rect = page.evaluate_script("window.__sent[0][1]")
    assert_operator rect["width"], :>, 100, "the app is told where the window is, in page pixels"

    scan "TAPE-1"
    assert_selector "h2", text: "Tape" # the counter went to the item scanned
    assert_selector "[data-role='wheels'][data-value='1']"
    assert_selector ".head-tape-row", text: "Tape"
    assert_selector ".head-tape-state[data-state='saved']", text: /saved/i, wait: 5
    tape = count.lines.find_by!(item: @tape)
    assert_equal 1, tape.reload.counted_quantity, "saved without pressing Next"

    # The wrong thing scanned: Undo, on the tape while the scanner is open, takes it back off and returns to the item
    # the counter was on.
    within(".head-tape") { click_on "Undo" }
    assert_text "Took that scan of Tape back off."
    assert_selector "h2", text: "Gloves"
    Timeout.timeout(5) { sleep 0.05 until tape.reload.counted_quantity.to_d.zero? }
    assert_no_selector ".head-tape-undo"

    # Scanning the same code again counts it again; nothing waits for Next.
    scan "TAPE-1"
    assert_selector "[data-role='wheels'][data-value='1']"
    scan "TAPE-1"
    assert_selector "[data-role='wheels'][data-value='2']"
    Timeout.timeout(5) { sleep 0.05 until tape.reload.counted_quantity == 2 }

    # A code that isn't in the count: amber, and kept to name later.
    scan "NEVER-SEEN"
    assert_selector "[data-scan='unknown']", wait: 5
    assert_selector ".head-tape-state[data-state='new']", text: /new code/i

    # Nothing in view: the pull gives up and says what to do.
    scan nil
    assert_text "Nothing read. Hold the red line across the barcode"

    # The app's × closes it: the full counter is back, Next under it.
    page.execute_script("window.__head({ event: 'closed' })")
    assert_selector "[data-scan='closed']"
    assert_no_selector ".head-next"
  end

  test "with no place chosen, a scan counts the item wherever it is in the count" do
    bin = create_location(@org, name: "Bin")
    bolts = create_item(@org, name: "Bolts")
    bolts.item_barcodes.create!(organization: @org, value: "BOLT-1")
    stock!(bolts, bin, 3, actor: @owner)
    count = start_count
    open_counter(count)
    assert_equal "", find("select#count-location", visible: :all).value, "All locations in this count"

    find(".head-shutter").click
    assert_selector "[data-scan='open']"
    scan "BOLT-1"
    assert_selector "h2", text: "Bolts"
    assert_selector ".head-tape-state[data-state='saved']", wait: 5
    assert_equal 1, count.lines.find_by!(item: bolts, location: bin).reload.counted_quantity
  end

  test "the Scan button pulls the counter's trigger while counting one at a time" do
    count = start_count
    open_counter(count)
    page.execute_script("document.querySelector(\"[aria-label='Scan a barcode']\").click()")
    assert_selector "[data-scan='open']", wait: 5 # closed: the first pull opens it
    page.execute_script("window.__code = 'GLOVE-1'; document.querySelector(\"[aria-label='Scan a barcode']\").click()")
    assert_selector ".head-tape-row", text: "Gloves", wait: 5
    assert_no_selector "dialog[open]" # not the full-screen scanner
  end

  test "with the scanner open, the camera, SCAN and Next fit an iPhone SE's screen in the app" do
    long = create_item(@org, name: "Air filter, primary, radial seal (AF-32533)")
    long.item_barcodes.create!(organization: @org, value: "AF-32533")
    stock!(long, @shelf, 2, actor: @owner)
    count = start_count
    # An iPhone SE's web view in the app: 375 wide, 554 tall under the title bar and above the tab bar.
    viewport(375, 554)
    open_counter(count)
    find(".head-shutter").click
    assert_selector "[data-scan='open']"
    scan "AF-32533"
    assert_selector "h2", text: "Air filter, primary, radial seal (AF-32533)"
    assert_selector ".head-tape-row", wait: 5
    page.execute_script("document.querySelector(\"[data-count-session-target='tally']\").scrollIntoView({ block: 'start' })")
    sleep 0.5 # the window's opening spring has settled
    sizes = page.evaluate_script(<<~JS)
      (() => {
        const box = sel => document.querySelector(sel).getBoundingClientRect()
        return { height: innerHeight, window: box(".head-window").height, scan: box(".head-trigger").bottom, next: box(".head-next").bottom }
      })()
    JS
    assert_operator sizes["window"], :>=, 88, "a usable camera window: #{sizes.inspect}"
    assert_operator sizes["scan"], :<=, sizes["height"], "SCAN in view: #{sizes.inspect}"
    assert_operator sizes["next"], :<=, sizes["height"], "Next in view: #{sizes.inspect}"
  end

  private

  def start_count
    Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
  end

  def open_counter(count)
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved", visible: :all
    click_on "One at a time"
    assert_selector "button[aria-pressed='true']", text: "One at a time"
    assert_selector "[data-scan='closed'] .head-shutter" # the counter is drawn, its scanner head connected
    page.execute_script(FAKE_APP)
  end

  # Pulls the trigger with the stand-in camera pointed at `code` (nil: nothing in view).
  def scan(code)
    page.execute_script("window.__code = #{code.to_json}")
    find(".head-trigger").click
  end
end
