require "application_system_test_case"

# Counting in the browser (and the installed web app) with no connection, offline
# the way OfflineNetwork goes offline.
class OfflineCountingTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork

  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    @item.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    stock!(@item, @shelf, 10, actor: @owner)
    @count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    sign_in_as @user
  end

  test "a count opened by tapping through the app opens again offline, and what's counted syncs within seconds" do
    open_count_by_tapping
    go_offline
    page.execute_script("location.reload()")

    assert_text "No signal. I'm keeping what you record on this device"
    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: "5"
    input.send_keys(:enter)
    assert_selector "[data-count-session-target='sync']", text: "1 item waiting to send"
    # Typed again: two entries on the device, but still one item waiting.
    input.fill_in with: "4"
    input.send_keys(:enter)
    stored = <<~JS
      const done = arguments[arguments.length - 1]
      const open = indexedDB.open("magpie-outbox:#{@user.id}:#{@org.slug}")
      open.onsuccess = () => { const all = open.result.transaction("operations").objectStore("operations").count(); all.onsuccess = () => done(all.result) }
      open.onerror = () => done(-1)
    JS
    Timeout.timeout(5) { sleep 0.05 until page.evaluate_async_script(stored) == 2 }
    assert_selector "[data-count-session-target='sync']", text: "1 item waiting to send"
    assert_nil @count.lines.sole.reload.counted_quantity

    # The phone says it's back a moment before the connection works, so the send on reconnecting fails. It's tried
    # again a second later, well inside the 15-second timer.
    network(offline: false)
    sleep 0.5
    OfflineNetwork::Unplug.on = false
    assert_selector "[data-count-session-target='sync']", text: "Saved", wait: 6
    assert_equal 4, @count.lines.sole.reload.counted_quantity
  end

  test "a hand scanner counts with no connection, and each scan is sent once when it's back (ADR-091)" do
    open_count_by_tapping
    go_offline
    page.execute_script("location.reload()")
    assert_text "No signal. I'm keeping what you record on this device"

    3.times do
      page.execute_script(<<~JS)
        for (const ch of "GLOVE-1") document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
        document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
      JS
    end
    assert_input "input[aria-label^='Counted quantity of Gloves']", "3"
    assert_selector "[data-count-session-target='sync']", text: "1 item waiting to send"
    assert_nil @count.lines.sole.reload.counted_quantity

    go_online
    assert_selector "[data-count-session-target='sync']", text: "Saved", wait: 6
    assert_equal 3, @count.lines.sole.reload.counted_quantity
    sleep 1 # nothing sent a second time
    assert_equal 3, @count.lines.sole.reload.counted_quantity
  end

  test "opening the app with no connection lists the counts saved on the device, and one opens from there" do
    open_count_by_tapping
    go_offline
    page.execute_script("location.assign('/?source=pwa')")

    assert_selector "h1", text: "You're offline"
    within("section", text: "Counts saved on this device") { click_on "#{@count.name} · #{@org.name}" }
    assert_selector "input[aria-label^='Counted quantity of Gloves']"
    assert_empty axe_violations, "the count opened offline"
  end

  test "a count counted online opens offline with what was counted, not as it was when it was opened" do
    open_count_by_tapping
    count_gloves "7"
    go_offline
    page.execute_script("location.reload()")

    assert_text "No signal. I'm keeping what you record on this device"
    assert_input "input[aria-label^='Counted quantity of Gloves']", "7"
    assert_selector "a", text: "To count (0)"
  end

  test "offline, a view drawn a moment late doesn't cover the tab tapped meanwhile" do
    back = create_location(@org, name: "Back room")
    3.times { |i| stock!(create_item(@org, name: "Washer #{i}"), back, 1, actor: @owner) }
    @count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    open_count_by_tapping
    count_gloves "4"
    go_offline

    # A busy phone is slow to read what's waiting on the device: the list drawn now, for every line, is ready only
    # after "To count" has been tapped and drawn.
    page.execute_script(<<~JS)
      const element = document.querySelector("[data-controller~='count-session']")
      const controller = Stimulus.getControllerForElementAndIdentifier(element, "count-session")
      const pending = controller.outbox.pending.bind(controller.outbox)
      controller.outbox.pending = () => {
        controller.outbox.pending = pending
        return new Promise(resolve => setTimeout(() => resolve(pending()), 1000))
      }
      window.lateDrawing = controller.renderOffline().then(() => { window.lateDrawn = true })
    JS
    click_on "To count (3)"
    assert_current_path(/filter=todo/)
    assert_selector "[data-count-session-target='row']", count: 3
    Timeout.timeout(5) { sleep 0.05 until page.evaluate_script("window.lateDrawn === true") }
    assert_selector "[data-count-session-target='row']", count: 3
    assert_no_selector "input[aria-label^='Counted quantity of Gloves']"
  end

  test "offline, every tab, place and search of a count works, with every line and what's waiting to be sent" do
    back = create_location(@org, name: "Back room")
    105.times { |i| stock!(create_item(@org, name: format("Washer %03d", i)), back, 1, actor: @owner) }
    # Label codes are random, and about one run in forty one of them held "104": searching "washer 104" offline found
    # that washer too. Online, a search matches a label code only whole; offline matches the same way.
    @org.items.find_by!(name: "Washer 060").update_columns(code: "I7Q104ZK3")
    @count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    open_count_by_tapping
    count_gloves "4"
    go_offline

    click_on "To count (105)"
    assert_current_path(/filter=todo/)
    assert_no_selector "input[aria-label^='Counted quantity of Gloves']"
    assert_selector "[data-count-session-target='row']", count: 100
    click_on "Show 5 more (5 left)"
    assert_selector "[data-count-session-target='row']", count: 105

    select "Shelf", from: "Counting at"
    assert_current_path(/location_id=#{@shelf.id}/)
    assert_text "Everything here is counted"
    click_on "All"
    assert_input "input[aria-label^='Counted quantity of Gloves']", "4"

    select "Back room", from: "Counting at"
    fill_in "Find an item in this count", with: "washer 104"
    assert_selector "[data-count-session-target='row']", count: 1
    input = find("input[aria-label='Counted quantity of Washer 104 at Back room']")
    input.fill_in with: "3"
    input.send_keys(:enter)
    assert_selector "[data-count-session-target='sync']", text: "1 item waiting to send"

    # Opening it again offline: what's waiting on the device shows, and the last view asked for.
    page.execute_script("location.reload()")
    assert_input "input[aria-label='Counted quantity of Washer 104 at Back room']", "3"
    assert_input "input[name='q']", "washer 104"
    assert_empty axe_violations, "a count drawn offline"

    go_online
    assert_selector "[data-count-session-target='sync']", text: "Saved", wait: 6
    assert_equal 3, @count.lines.joins(:item).find_by(items: { name: "Washer 104" }).counted_quantity
  end

  test "tapping into a stored count with no connection opens it in the page, as the native apps need" do
    open_count_by_tapping
    click_on "Counts", match: :first
    assert_selector "h1", text: "Counts"
    go_offline
    page.execute_script("window.stillHere = true")

    find("a[href$='/counts/#{@count.id}']", match: :first).click
    assert_selector "input[aria-label^='Counted quantity of Gloves']"
    assert page.evaluate_script("window.stillHere === true"), "Turbo showed the stored copy; the page wasn't loaded again"
    assert_text "No signal. I'm keeping what you record on this device"
  end

  test "without a built-in barcode reader, a count screen keeps the camera's reader on the device for scanning offline" do
    browser = page.driver.browser
    script = browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: "delete window.BarcodeDetector")
    visit in_org(@org, "/counts")
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      caches.open("assets-v1").then(async cache => {
        for (const request of await cache.keys()) if (request.url.includes("zxing")) await cache.delete(request)
      }).then(() => done(), () => done())
    JS
    open_count_by_tapping
    stored = -> { page.evaluate_async_script("caches.open('assets-v1').then(c => c.keys()).then(k => arguments[0](k.filter(r => r.url.includes('zxing')).length))") }
    Timeout.timeout(5) { sleep 0.1 until stored.call == 3 }

    go_offline
    assert page.evaluate_async_script("import('@zxing/browser').then(m => arguments[0](!!m.BrowserMultiFormatReader), () => arguments[0](false))")
  ensure
    browser&.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end

  test "a count whose counting has finished isn't kept for offline use" do
    open_count_by_tapping
    @count.update_columns(status: "in_review")
    visit in_org(@org, "/counts/#{@count.id}") # goes to its review
    assert_text "In review"
    go_offline
    page.execute_script("location.assign('/')")

    assert_selector "h1", text: "You're offline"
    assert_no_text "Counts saved on this device"
  end

  test "finishing offline: kept on the device through a reload, then sent after what was counted" do
    open_count_by_tapping
    go_offline
    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: "4"
    input.send_keys(:enter)
    assert_selector "[data-count-session-target='sync']", text: "1 item waiting to send"

    message = accept_confirm(wait: 10) { click_on "Done counting" }
    assert_equal "Finish counting? Next you'll check any differences before stock changes.", message
    assert_text "You're offline, so this is kept on this device. I'll send it the moment we're back online."
    assert_text "1 of 1 counted."
    assert_no_selector "input[aria-label^='Counted quantity of Gloves']"
    assert @count.reload.in_progress?

    page.execute_script("location.reload()") # still finished on this device
    assert_text "You're offline, so this is kept on this device."
    assert_no_button "Done counting"

    go_online
    assert_selector "h1", text: "Counting finished", wait: 20
    assert @count.reload.in_review?
    assert_equal 4, @count.lines.sole.counted_quantity
    assert_equal 1, AuditEvent.where(action: "stock_count.submitted", auditable: @count).count
  end

  private

  # As on a phone: the app is already open (and its service worker in charge) when someone taps into the count.
  def open_count_by_tapping
    visit in_org(@org, "/counts")
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("!!navigator.serviceWorker?.controller") }
    forget_other_tests_counts
    find("a[href$='/counts/#{@count.id}']", match: :first).click
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    wait_for_count_on_device
  end

  # The count's lines kept on the device (count-session#loadSnapshot), which counting offline works from. "Saved"
  # shows as the page opens, before they're in: going offline sooner, a slow machine (CI) finished with the page
  # load's numbers ("1 of 1 not counted yet").
  def wait_for_count_on_device
    Timeout.timeout(10) do
      sleep 0.1 until page.evaluate_async_script(<<~JS, "#{@user.id}:#{@org.slug}", "count:#{@count.id}")
        const [scope, key, done] = arguments
        import("lib/kv").then(({ KV }) => new KV(scope).get(key)).then(snapshot => done(!!snapshot?.lines), () => done(false))
      JS
    end
  end

  # Waits for it: offline, the list is drawn again once the lines on the device are read.
  def assert_input(selector, value)
    assert find(selector) { |input| input.value == value }
  end

  # Online: until the server's answer is back (the line's tick), not just "Saved", which shows before anything's sent.
  def count_gloves(quantity)
    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: quantity
    input.send_keys(:enter)
    assert_selector "[data-line-id='#{@count.lines.joins(:item).find_by!(items: { name: "Gloves" }).id}'] [title='Counted']"
  end

  # The browser keeps the worker's caches from one test to the next. On a real device, signing out or another person
  # signing in clears them.
  def forget_other_tests_counts
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      caches.open("pages-v1").then(async cache => {
        for (const request of await cache.keys()) if (new URL(request.url).pathname !== "/offline") await cache.delete(request)
      }).then(() => done(), () => done())
    JS
  end
end
