# Captures the screenshots on the public site (ADR-036) from the real app, so
# they're never mock-ups and can be refreshed after the UI changes:
#
#   bin/dev                                  # the app, with `bin/rails db:seed` and `bin/rails demo:large` data
#   ruby script/marketing_screenshots.rb     # BASE_URL=http://localhost:3000 by default
#
# Signs in as the example businesses' logins (db/seeds/industry_examples.rb,
# Kestrel Steel), takes each shot at phone or desktop size, and writes WebP
# files to app/assets/images/marketing. Needs Chrome and cwebp.
#
#   THEME=dark ruby script/marketing_screenshots.rb   # the dark set (name-dark.webp), shown to visitors in dark mode
require "capybara"
require "selenium-webdriver"
require "fileutils"
require "tmpdir"
require "base64"
require "uri"

BASE_URL = ENV.fetch("BASE_URL", "http://localhost:3000")
PASSWORD = "demo password 123"
OUT = File.expand_path("../app/assets/images/marketing", __dir__)
ONLY = ENV["ONLY"]&.split(",")
DARK = ENV["THEME"] == "dark"

PHONE = { width: 390, height: 844, mobile: true }.freeze
DESKTOP = { width: 1280, height: 800, mobile: false }.freeze

# name, login, size, path (after /o/<slug>; "KESTREL" uses Kestrel Steel, "DEMO" the demo café), optional step, and optionally
# { scroll: false } to keep where the page put itself (a count on a phone brings its counter to the top),
# { camera: true } for a pretend camera filming one of the app's own labels, and { after: } to tidy up after the shot.
SHOTS = [
  [ "dashboard", "demo@example.com", DESKTOP, "KESTREL/" ],
  [ "reorder", "demo@example.com", DESKTOP, "KESTREL/purchase_orders/reorder" ],
  [ "counts", "demo@example.com", DESKTOP, "KESTREL/counts" ],
  [ "accuracy", "demo@example.com", DESKTOP, "KESTREL/reports/count_accuracy?view=trend" ],
  [ "purchase-orders", "demo@example.com", DESKTOP, "KESTREL/purchase_orders" ],
  [ "checkouts", "demo@example.com", DESKTOP, "KESTREL/checkouts" ],
  [ "count-phone", "demo@example.com", PHONE, "KESTREL/counts", ->(s) { s.first("a[href*='/counts/']", text: /Spot check/).click }, { scroll: false } ],
  [ "item-phone", "demo@example.com", PHONE, "KESTREL/items", ->(s) { s.first("a[href*='/items/']:not([href$='/new']):not([href*='archived'])").click } ],
  [ "cafe-today", "cafe.crew@example.com", PHONE, "/" ],
  [ "cafe-waste", "cafe.crew@example.com", PHONE, "/waste", ->(s) { s.first("a[href*='item_id']", minimum: 0)&.click || s.find("input[name=q]").send_keys("oat") } ],
  [ "cafe-waste-report", "cafe.owner@example.com", DESKTOP, "/reports/movements?view=waste" ],
  [ "trades-today", "plumbing.tech@example.com", PHONE, "/" ],
  [ "trades-use", "plumbing.tech@example.com", PHONE, "/use", lambda { |s|
    s.find("input[name=q]").send_keys("elbow")
    s.find("a", text: "copper elbow").click
    s.fill_in "job_reference", with: "RO 4512"
  } ],
  [ "trades-restock", "plumbing.tech@example.com", PHONE, "/restock" ],
  [ "trades-kits", "plumbing.tech@example.com", PHONE, "/use", ->(s) { s.click_on("Water heater install") } ],
  [ "salon-today", "salon.stylist@example.com", PHONE, "/" ],
  [ "salon-kit", "salon.stylist@example.com", PHONE, "/use", ->(s) { s.click_on("Full colour") } ],
  [ "salon-sales", "salon.owner@example.com", DESKTOP, "/imports", ->(s) { sales_preview(s) }, { scroll: false } ],
  [ "clothing-grid", "clothing.owner@example.com", DESKTOP, "/items", ->(s) { s.visit(s.current_url.sub(%r{/items.*}, "/products/#{product_id(s)}")) } ],
  [ "clothing-sales", "clothing.owner@example.com", DESKTOP, "/imports", ->(s) { sales_preview(s) }, { scroll: false } ],
  [ "clothing-today", "clothing.staff@example.com", PHONE, "/" ],
  [ "tools-item", "construction.owner@example.com", PHONE, "/items", ->(s) { s.click_on("Circular saw 7-1/4 in", match: :first) } ],
  # The industry pages added with ADR-085, from their example businesses (db/seeds/industry_examples.rb).
  [ "warehouse-today", "warehouse.staff@example.com", PHONE, "/" ],
  [ "warehouse-move", "warehouse.staff@example.com", PHONE, "/transfers/new", lambda { |s|
    pick(s, "box", "Shipping box")
    prefill(s, "from_location_id" => /Receiving/)
    prefill(s, "to_location_id" => /Shelf B/)
    s.find("#transfer_quantity").set("250")
  } ],
  [ "construction-today", "construction.crew@example.com", PHONE, "/" ],
  [ "construction-checkout", "construction.crew@example.com", PHONE, "/checkouts/new", ->(s) { pick(s, "hammer", "Rotary hammer drill") } ],
  [ "construction-use", "construction.crew@example.com", PHONE, "/use", lambda { |s|
    pick(s, "screws", "Deck screws")
    s.fill_in "job_reference", with: "Lot 14 framing"
  } ],
  [ "auto-today", "auto.tech@example.com", PHONE, "/" ],
  [ "auto-use", "auto.tech@example.com", PHONE, "/use", lambda { |s|
    pick(s, "D1210", "Front brake pads")
    s.fill_in "job_reference", with: "RO 2291"
  } ],
  [ "auto-delivery", "auto.tech@example.com", PHONE, "/deliveries" ],
  [ "retail-today", "retail.staff@example.com", PHONE, "/" ],
  [ "retail-damaged", "retail.staff@example.com", PHONE, "/waste", ->(s) { pick(s, "mug", "Maple leaf mug") } ],
  [ "retail-sales", "retail.owner@example.com", DESKTOP, "/imports", ->(s) { sales_preview(s) }, { scroll: false } ],
  [ "office-today", "office.staff@example.com", PHONE, "/" ],
  [ "office-use", "office.staff@example.com", PHONE, "/use", ->(s) { pick(s, "toner", "Toner cartridge 58A") } ],
  [ "office-shopping", "office.owner@example.com", DESKTOP, "/shopping-list" ],
  [ "small-today", "small.staff@example.com", PHONE, "/" ],
  [ "small-import", "small.owner@example.com", DESKTOP, "/imports", ->(s) { sales_preview(s, /juniper-stock/) }, { scroll: false } ],
  # The counter's scanner (ADR-070): one press of SCAN reads the label in its window and counts it. Undone afterwards,
  # so the demo's numbers (which other shots describe) stay as they were.
  [ "count-scan-phone", "demo@example.com", PHONE, "KESTREL/counts", ->(s) { scan_with_the_counter(s) },
    { scroll: false, camera: true, after: ->(s) { s.find(".head-tape-undo").click; sleep 1 } } ]
].freeze

# The spot check's counted item with a barcode: its label is what the pretend camera films, so the scan adds to a line
# already counted and the count's progress doesn't change.
CAMERA_FEED = File.join(Dir.tmpdir, "marketing-shots-camera.y4m")

def film_counted_label(session)
  session.visit "/o/kestrel-steel/counts"
  session.first("a[href*='/counts/']", text: /Spot check/).click
  session.assert_current_path(%r{/counts/\d+\z}) # the count's page, not the list it was opened from
  line = session.evaluate_async_script(<<~JS, "#{session.current_path}/snapshot.json")
    const [url, done] = arguments
    fetch(url, { headers: { Accept: "application/json" } }).then(r => r.json()).then(data => {
      const line = data.lines.find(l => l.status === "counted" && l.barcodes && l.barcodes.length)
      done(line ? { item_id: line.item_id, name: line.item_name } : null)
    }).catch(() => done(null))
  JS
  raise "The spot check has no counted line with a barcode to film" unless line
  session.visit "/o/kestrel-steel/labels/new?item_ids[]=#{line['item_id']}"
  session.find("label", text: /Best for handheld laser scanners/).click
  sleep 0.5
  clip = session.evaluate_script(<<~JS)
    (() => { const r = document.querySelector("[data-label-preview-target='barcode']").getBoundingClientRect()
             return { x: r.left + scrollX, y: r.top + scrollY, width: r.width, height: r.height, scale: 2 } })()
  JS
  label, frame = File.join(Dir.tmpdir, "marketing-shots-label.png"), File.join(Dir.tmpdir, "marketing-shots-frame.png")
  File.binwrite(label, Base64.decode64(session.driver.browser.execute_cdp("Page.captureScreenshot", format: "png", clip:, captureBeyondViewport: true)["data"]))
  # The label on a steel shelf, a little turned, as a phone held up to it sees it.
  system("magick", "-size", "1280x720", "gradient:#8a939f-#4b535e", "(", label, "-resize", "760x", "-background", "none", "-rotate", "-2", ")",
         "-gravity", "center", "-composite", frame, exception: true)
  system("ffmpeg", "-loglevel", "error", "-y", "-loop", "1", "-i", frame, "-t", "1", "-r", "10", "-pix_fmt", "yuv420p", CAMERA_FEED, exception: true)
  puts "filming #{line['name']}"
end

def scan_with_the_counter(session)
  session.first("a[href*='/counts/']", text: /Spot check/).click
  session.assert_selector("[data-scan='closed'] .head-shutter")
  session.find(".head-shutter").click
  session.assert_selector("[data-scan='open']", wait: 10)
  sleep 1.5 # the camera's picture settles
  session.find(".head-trigger").click
  session.assert_selector(".head-tape-state[data-state='saved']", wait: 10)
  session.execute_script("document.querySelector(\"[data-count-session-target='tally']\").scrollIntoView({ block: 'start' })")
end

# A sales import (ADR-068), or any import, opens on its columns; the preview is below them.
def sales_preview(session, file = /square-items/)
  session.first("a.row-link", text: file).click
  session.assert_selector("main section.mt-8")
  session.execute_script("document.querySelector('main section.mt-8').scrollIntoView()")
end

# An item chosen on a screen that starts by asking which one (stock_operations/_pick_item).
def pick(session, query, name)
  session.find("input[name=q]").send_keys(query)
  session.find("a", text: name, match: :first).click
end

# Choices made by the page's own address, as following a link to it would: { "select id" => option text }.
def prefill(session, choices)
  params = choices.to_h { |field, text| [ field, session.find("##{field}").find("option", text:)[:value] ] }
  session.visit("#{session.current_url}#{session.current_url.include?('?') ? '&' : '?'}#{URI.encode_www_form(params)}")
end

def product_id(session)
  session.visit(session.current_url.sub(%r{/items.*}, "/items?q=Classic%20tee"))
  session.first("a[href*='/items/']", text: "Classic tee").click
  session.find("a", text: "See the grid")[:href][%r{/products/(\d+)}, 1]
end

CHROME = %w[--headless=new --hide-scrollbars --disable-dev-shm-usage --window-size=1440,1000 --force-color-profile=srgb].freeze
{ shots: [], shots_camera: [ "--use-fake-ui-for-media-stream", "--use-fake-device-for-media-stream", "--use-file-for-fake-video-capture=#{CAMERA_FEED}" ] }.each do |driver, extra|
  Capybara.register_driver(driver) do |app|
    options = Selenium::WebDriver::Chrome::Options.new
    (CHROME + extra).each { |a| options.add_argument(a) }
    Capybara::Selenium::Driver.new(app, browser: :chrome, options:)
  end
end
Capybara.run_server = false
Capybara.app_host = BASE_URL
Capybara.default_max_wait_time = 10

FileUtils.mkdir_p(OUT)

def open_session(driver)
  session = Capybara::Session.new(driver)
  session.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: DARK ? "dark" : "light" } ])
  session
end

plain = open_session(:shots)
camera = nil # opened when a camera shot comes up, after its label is filmed
signed_in = {}

def sign_in(session, email)
  session.driver.browser.manage.delete_all_cookies
  session.visit "/users/sign_in"
  session.fill_in "Email", with: email
  session.fill_in "Password", with: PASSWORD
  session.click_on "Sign in"
  session.assert_no_current_path("/users/sign_in", wait: 10)
  # The beta's strip (ADR-037) isn't part of the screen being shown.
  session.execute_script("try { sessionStorage.setItem('dismissed:beta-banner', '1') } catch {}")
end

Dir.mktmpdir do |tmp|
  SHOTS.each do |name, email, size, path, step, options = {}|
    next if ONLY && !ONLY.include?(name)
    if options[:camera] && !camera
      if signed_in[plain] != "demo@example.com"
        sign_in(plain, "demo@example.com")
        signed_in[plain] = "demo@example.com"
      end
      film_counted_label(plain)
      camera = open_session(:shots_camera)
    end
    session = options[:camera] ? camera : plain
    browser = session.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: size[:width], height: size[:height], deviceScaleFactor: 2, mobile: size[:mobile])
    # A phone is a touch screen, which is what starts counting one at a time.
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: size[:mobile], maxTouchPoints: size[:mobile] ? 5 : 1)
    if signed_in[session] != email
      sign_in(session, email)
      signed_in[session] = email
    end
    prefix = session.current_url[%r{/o/[^/]+}]
    target = path.sub("KESTREL/", "/o/kestrel-steel/").sub("DEMO/", "/o/daybreak-coffee/")
    target = "#{prefix}#{path}".sub(%r{/\z}, "/") unless target.start_with?("/o/")
    session.execute_script("try { Object.keys(localStorage).filter(k => /^magpie:(count|walk)-mode/.test(k)).forEach(k => localStorage.removeItem(k)) } catch {}")
    session.visit target
    step&.call(session)
    sleep 1
    session.execute_script("document.getElementById('flash')?.remove()")
    session.execute_script("window.scrollTo(0, 0)") unless options[:scroll] == false
    png = File.join(tmp, "#{name}.png")
    session.save_screenshot(png)
    file = "#{name}#{'-dark' if DARK}.webp"
    system("cwebp", "-quiet", "-q", "82", png, "-o", File.join(OUT, file), exception: true)
    options[:after]&.call(session)
    puts file
  end
end
FileUtils.rm_f(CAMERA_FEED)
