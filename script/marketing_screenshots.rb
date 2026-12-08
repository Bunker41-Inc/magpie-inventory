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

BASE_URL = ENV.fetch("BASE_URL", "http://localhost:3000")
PASSWORD = "demo password 123"
OUT = File.expand_path("../app/assets/images/marketing", __dir__)
ONLY = ENV["ONLY"]&.split(",")
DARK = ENV["THEME"] == "dark"

PHONE = { width: 390, height: 844, mobile: true }.freeze
DESKTOP = { width: 1280, height: 800, mobile: false }.freeze

# name, login, size, path (after /o/<slug>; "KESTREL" uses Kestrel Steel), optional step, and optionally
# { scroll: false } to keep where the page put itself (a count on a phone brings its counter to the top)
SHOTS = [
  [ "dashboard", "demo@example.com", DESKTOP, "KESTREL/" ],
  [ "reorder", "demo@example.com", DESKTOP, "KESTREL/purchase_orders/reorder" ],
  [ "counts", "demo@example.com", DESKTOP, "KESTREL/counts" ],
  [ "accuracy", "demo@example.com", DESKTOP, "KESTREL/reports/accuracy_trend" ],
  [ "purchase-orders", "demo@example.com", DESKTOP, "KESTREL/purchase_orders" ],
  [ "checkouts", "demo@example.com", DESKTOP, "KESTREL/checkouts" ],
  [ "count-phone", "demo@example.com", PHONE, "KESTREL/counts", ->(s) { s.first("a[href*='/counts/']", text: /Spot check/).click }, { scroll: false } ],
  [ "item-phone", "demo@example.com", PHONE, "KESTREL/items", ->(s) { s.first("a[href*='/items/']:not([href$='/new']):not([href*='archived'])").click } ],
  [ "cafe-today", "cafe.crew@example.com", PHONE, "/" ],
  [ "cafe-waste", "cafe.crew@example.com", PHONE, "/waste", ->(s) { s.first("a[href*='item_id']")&.click || s.find("input[name=q]").send_keys("oat") } ],
  [ "cafe-waste-report", "cafe.owner@example.com", DESKTOP, "/reports/waste" ],
  [ "trades-today", "plumbing.tech@example.com", PHONE, "/" ],
  [ "trades-use", "plumbing.tech@example.com", PHONE, "/use", lambda { |s|
    s.find("select#job_id").find("option", text: /Smith bathroom/).select_option
    s.assert_selector("select#job_id option[selected]", text: /Smith bathroom/)
    s.find("input[name=q]").send_keys("elbow")
    s.find("a", text: "copper elbow").click
    s.assert_text "For J-"
  } ],
  [ "trades-restock", "plumbing.tech@example.com", PHONE, "/restock" ],
  [ "trades-kits", "plumbing.tech@example.com", PHONE, "/use", ->(s) { s.click_on("Water heater install") } ],
  [ "salon-today", "salon.stylist@example.com", PHONE, "/" ],
  [ "salon-kit", "salon.stylist@example.com", PHONE, "/use", ->(s) { s.click_on("Full colour") } ],
  [ "salon-sales", "salon.owner@example.com", DESKTOP, "/imports", ->(s) { sales_preview(s) }, { scroll: false } ],
  [ "clothing-grid", "clothing.owner@example.com", DESKTOP, "/items", ->(s) { s.visit(s.current_url.sub(%r{/items.*}, "/products/#{product_id(s)}")) } ],
  [ "clothing-sales", "clothing.owner@example.com", DESKTOP, "/imports", ->(s) { sales_preview(s) }, { scroll: false } ],
  [ "clothing-today", "clothing.staff@example.com", PHONE, "/" ],
  [ "tools-item", "demo@example.com", PHONE, "HARDWARE/items", ->(s) { s.click_on("Cordless drill 18V", match: :first) } ]
].freeze

# A sales import (ADR-068) opens on its columns; the preview is below them.
def sales_preview(session)
  session.first("a.row-link", text: /square-items/).click
  session.assert_selector("main section.mt-8")
  session.execute_script("document.querySelector('main section.mt-8').scrollIntoView()")
end

def product_id(session)
  session.visit(session.current_url.sub(%r{/items.*}, "/items?q=Classic%20tee"))
  session.first("a[href*='/items/']", text: "Classic tee").click
  session.find("a", text: "See the grid")[:href][%r{/products/(\d+)}, 1]
end

Capybara.register_driver(:shots) do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  %w[--headless=new --hide-scrollbars --disable-dev-shm-usage --window-size=1440,1000 --force-color-profile=srgb].each { |a| options.add_argument(a) }
  Capybara::Selenium::Driver.new(app, browser: :chrome, options:)
end
Capybara.run_server = false
Capybara.app_host = BASE_URL
Capybara.default_max_wait_time = 10

FileUtils.mkdir_p(OUT)
session = Capybara::Session.new(:shots)
browser = session.driver.browser
browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: DARK ? "dark" : "light" } ])
signed_in = nil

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
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: size[:width], height: size[:height], deviceScaleFactor: 2, mobile: size[:mobile])
    # A phone is a touch screen, which is what starts counting one at a time.
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: size[:mobile], maxTouchPoints: size[:mobile] ? 5 : 1)
    if signed_in != email
      sign_in(session, email)
      signed_in = email
    end
    prefix = session.current_url[%r{/o/[^/]+}]
    target = path.sub("KESTREL/", "/o/kestrel-steel/").sub("HARDWARE/", "/o/demo-hardware-co/")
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
    puts file
  end
end
