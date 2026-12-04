require "application_system_test_case"

# Counting in the browser (and the installed web app) with no connection. Going
# offline takes two switches: Chrome's network emulation covers the page, but
# not the service worker's own requests, so the test server also drops every
# connection, the way an unreachable server would.
class OfflineCountingTest < ApplicationSystemTestCase
  include AccessibilityAudit

  class Unplug
    class << self
      attr_accessor :on
    end

    def initialize(app) = @app = app

    def call(env)
      return @app.call(env) unless self.class.on
      env["rack.hijack"].call.close
      [ -1, {}, [] ]
    end
  end

  UNPLUGGABLE = Unplug.new(Capybara.app)

  setup do
    @app_before = Capybara.app
    Capybara.app = UNPLUGGABLE
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    @item.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    stock!(@item, @shelf, 10, actor: @owner)
    @count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    sign_in_as @user
  end

  teardown do
    go_online if Unplug.on
    Capybara.app = @app_before
  end

  test "a count opened by tapping through the app opens again offline, and what's counted syncs within seconds" do
    open_count_by_tapping
    go_offline
    page.execute_script("location.reload()")

    assert_text "You're offline. Counts you record are saved on this device"
    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: "4"
    input.send_keys(:enter)
    assert_selector "[data-count-session-target='sync']", text: "1 saved offline — will sync"
    assert_nil @count.lines.sole.reload.counted_quantity

    # The phone says it's back a moment before the connection works, so the send on reconnecting fails. It's tried
    # again a second later, well inside the 15-second timer.
    network(offline: false)
    sleep 0.5
    Unplug.on = false
    assert_selector "[data-count-session-target='sync']", text: "Saved", wait: 6
    assert_equal 4, @count.lines.sole.reload.counted_quantity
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

    assert_text "You're offline. Counts you record are saved on this device"
    assert_input "input[aria-label^='Counted quantity of Gloves']", "7"
    assert_selector "a", text: "To count (0)"
  end

  test "offline, every tab, place and search of a count works, with every line and what's waiting to be sent" do
    back = create_location(@org, name: "Back room")
    105.times { |i| stock!(create_item(@org, name: format("Washer %03d", i)), back, 1, actor: @owner) }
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
    assert_selector "[data-count-session-target='sync']", text: "1 saved offline — will sync"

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
    assert_text "You're offline. Counts you record are saved on this device"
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

  private

  # As on a phone: the app is already open (and its service worker in charge) when someone taps into the count.
  def open_count_by_tapping
    visit in_org(@org, "/counts")
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("!!navigator.serviceWorker?.controller") }
    forget_other_tests_counts
    find("a[href$='/counts/#{@count.id}']", match: :first).click
    assert_selector "[data-count-session-target='sync']", text: "Saved"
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

  def go_offline
    Unplug.on = true
    network(offline: true)
  end

  def go_online
    Unplug.on = false
    network(offline: false)
  end

  def network(offline:)
    browser = page.driver.browser
    browser.execute_cdp("Network.enable")
    browser.execute_cdp("Network.emulateNetworkConditions", offline:, latency: 0, downloadThroughput: -1, uploadThroughput: -1)
  end
end
