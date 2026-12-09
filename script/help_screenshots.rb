# Captures the screenshots in the help guides (ADR-039) from the real app, so
# they're never mock-ups and can be refreshed after the UI changes:
#
#   bin/rails server -p 3010                 # without BETA=1, so the beta's strip and badge stay out;
#                                            # with `bin/rails db:seed` and `bin/rails demo:large` data
#   BASE_URL=http://localhost:3010 ruby script/help_screenshots.rb
#   BASE_URL=http://localhost:3010 THEME=dark ruby script/help_screenshots.rb   # name-dark.webp
#   ONLY=counts-review,po-receive ...        # just these
#
# Signs in as the example businesses' logins (db/seeds/industry_examples.rb,
# Kestrel Steel), opens each screen at phone or desktop size, crops to the part
# a guide is about, and writes WebP files to app/assets/images/help. Steps only
# open things; nothing is saved. Needs Chrome and cwebp.
require "capybara"
require "selenium-webdriver"
require "fileutils"
require "tmpdir"
require "base64"
require "json"

BASE_URL = ENV.fetch("BASE_URL", "http://localhost:3010")
PASSWORD = "demo password 123"
OUT = File.expand_path("../app/assets/images/help", __dir__)
ONLY = ENV["ONLY"]&.split(",")
DARK = ENV["THEME"] == "dark"

PHONE = { width: 390, height: 844, mobile: true }.freeze
DESKTOP = { width: 1280, height: 800, mobile: false }.freeze
DEMO = "demo@example.com"

# Each shot: name (-phone ones at phone size), login, path ("KESTREL/…" and
# "HARDWARE/…" are demo@example.com's organizations; otherwise after the
# login's own /o/<slug>, unless tenant: false), and optionally crop (a CSS
# selector, or several for a box around them all; the whole screen when left
# out), max (the tallest crop, in CSS pixels), tall (a window as tall as the
# page even for a crop on the first screen, so a form's pinned buttons sit at
# its end, not over the crop) and step (what to open).
# Ids are records in the demo data (`bin/rails db:seed`, `bin/rails demo:large`);
# after rebuilding it, check the ones a shot names still show the same thing.
# The records the shots open, found by what they are (script/help_screenshot_ids.rb): ids change with every reseed.
ID = JSON.parse(IO.popen(%w[bin/rails runner script/help_screenshot_ids.rb], chdir: File.expand_path("..", __dir__), &:read))

SHOTS = [
  # Start here
  { name: "overview-home-phone", path: "KESTREL/" },
  { name: "overview-home", path: "KESTREL/", crop: "main" },
  { name: "overview-more-phone", path: "KESTREL/",
    step: ->(s) { s.find("nav[aria-label='Primary'] a[href='#more']").click; s.assert_selector("#more-menu .sheet-panel", visible: true) } },
  { name: "getting-started-home", login: "plumbing.owner@example.com", path: "/", crop: "main" },
  { name: "getting-started-count-phone", path: "HARDWARE/counts", step: ->(s) { s.click_on("Full count", match: :first) },
    crop: [ "[data-count-session-target='progress']", "[data-count-session-target='tally']" ] }, # one at a time, as a phone opens it
  { name: "getting-started-finished", path: "HARDWARE/counts", crop: "main",
    step: ->(s) { s.click_on("Shop count", match: :first); s.find("a", text: /\ADifferences/).click } },
  { name: "setup-organization", path: "/organizations/new", tenant: false, crop: "main" },
  { name: "setup-settings", path: "KESTREL/settings/organization", crop: "main" },
  { name: "setup-add-location", path: "KESTREL/locations/new", crop: "main", step: ->(s) { s.find("summary", text: /Adding several/).click } },
  { name: "setup-invite", path: "KESTREL/settings/invitations/new", crop: "main" },
  { name: "import-new", login: "clothing.owner@example.com", path: "/imports/new", crop: "main" }, # a shop, so Sales or usage is offered (ADR-068)
  { name: "devices-sidebar", path: "KESTREL/", crop: "aside[aria-label='Main']", max: 800 },
  { name: "devices-account", path: "/account", tenant: false },

  # Items and places
  { name: "item-add-form", path: "KESTREL/items/new", crop: "main", step: ->(s) { s.find("summary", text: /More details/).click } },
  { name: "item-page", path: "KESTREL/items/#{ID["fluid"]}", crop: "main" }, # transmission fluid
  { name: "item-list", path: "KESTREL/items", crop: "main" },
  { name: "item-list-filters", path: "KESTREL/items", crop: "main", step: ->(s) { s.find("summary", text: /\AFilter/, match: :first).click } },
  { name: "item-list-bulk", path: "KESTREL/items?q=oil+filter", # the bar is fixed to the bottom of the screen
    step: ->(s) { s.all("input[name='item_ids[]']").first(3).each(&:click) } },
  { name: "locations-new", path: "KESTREL/locations/new?parent_id=#{ID["aisle_03"]}", crop: "main", # inside Aisle 03
    step: lambda { |s|
      s.find("summary", text: /Adding several/).click
      s.find("textarea[name=names]").send_keys("Shelf G", :enter, "Shelf H", :enter, "Shelf J")
    } },
  { name: "locations-tree", path: "KESTREL/locations", crop: "main",
    step: ->(s) { s.find("button[aria-label='Sublocations of Heavy Diesel Stores']").click } },
  { name: "custom-fields-list", path: "KESTREL/settings/custom_fields", crop: "main" },
  { name: "custom-fields-on-item", path: "KESTREL/items/#{ID["o_ring"]}", crop: "main aside > section:first-child" }, # an O-ring
  { name: "units-list", path: "KESTREL/settings/units", crop: "main" },
  { name: "packs-item", path: "KESTREL/items/#{ID["fluid"]}", crop: "#packs" },
  { name: "sizes-new", login: "clothing.owner@example.com", path: "/products/new", crop: "main",
    step: lambda { |s|
      s.fill_in "Name", with: "Rain jacket"
      s.fill_in "SKU start", with: "JKT"
      values = s.all(:field, "Its values, separated by commas")
      values[0].set("S, M, L, XL")
      values[1].set("Black, Olive")
    } },
  { name: "sizes-grid", login: "clothing.owner@example.com", path: "/products/#{ID["classic_tee"]}", crop: "main" }, # Classic tee
  { name: "sizes-grid-edit", login: "clothing.owner@example.com", path: "/products/#{ID["classic_tee"]}", crop: "main", step: ->(s) { s.click_on("Type in stock") } }, # Classic tee
  { name: "lots-list", path: "KESTREL/items/#{ID["anti_seize"]}/lots", crop: "main" }, # anti-seize
  { name: "serials-list", path: "KESTREL/items/#{ID["lifeline"]}/serials", crop: "main" }, # self-retracting lifeline

  # Stock changes
  { name: "stock-update-form", path: "KESTREL/adjustments/new?item_id=#{ID["oil_filter"]}", crop: "main" }, # an oil filter
  { name: "stock-update-lots", path: "KESTREL/adjustments/new?item_id=#{ID["grease"]}&change=remove", crop: "main" }, # lot-tracked grease
  { name: "stock-move-phone", path: "KESTREL/transfers/new?item_id=#{ID["oil_filter"]}", crop: "main",
    # The oil filter is on one shelf, so From is already chosen: only where it goes.
    step: ->(s) { s.find("select#to_location_id", visible: :all).find("option", text: "Field service truck 3", match: :first, visible: :all).select_option } },
  { name: "use-job-phone", login: "plumbing.tech@example.com", path: "/use",
    step: lambda { |s|
      s.find("input[name=q]").send_keys("elbow")
      s.find("a", text: "copper elbow").click
      s.fill_in "job_reference", with: "RO 4512"
    } },
  { name: "use-kit-phone", login: "salon.stylist@example.com", path: "/use", step: ->(s) { s.click_on("Full colour") } },
  { name: "kits-list", login: "salon.owner@example.com", path: "/kits", crop: "main" },
  { name: "restock-van-phone", login: "plumbing.tech@example.com", path: "/restock" },
  { name: "sites-overview", path: "KESTREL/sites", crop: "main" },
  { name: "sites-table", path: "KESTREL/sites?state=low", crop: "#site-stock" },
  { name: "approvals-settings", path: "KESTREL/settings/organization", crop: "#approvals" },
  { name: "approvals-request", path: "KESTREL/adjustment_requests/#{ID["approval"]}", crop: "main" }, # the first waiting for approval
  { name: "approvals-waiting", path: "KESTREL/adjustment_requests", step: ->(s) { s.find("input[aria-label='Select #{ID["approval_ref"]}']").click } },
  { name: "activity-list", path: "KESTREL/activity", crop: "main" },
  { name: "activity-entry", path: "KESTREL/activity/#{ID["approved_removal"]}", crop: "main" }, # an approved removal
  { name: "activity-item-history", path: "KESTREL/items/#{ID["grease"]}/history", crop: "main" },

  # Counting
  { name: "counts-new", path: "KESTREL/counts/new", crop: "main", step: ->(s) { s.find("summary", text: "Options").click } },
  { name: "counts-counting-phone", path: "KESTREL/counts/#{ID["spot_check"]}", crop: "[data-count-session-target='tally']" }, # in progress, one at a time
  # The counter's scanner (ADR-070), open and aimed at a label (out of focus, as the pretend camera films it).
  { name: "counts-scanner-phone", camera: true, path: "KESTREL/counts/#{ID["spot_check"]}", crop: "[data-count-session-target='tally']",
    step: ->(s) { s.find(".head-shutter").click; s.assert_selector("[data-scan='open']"); sleep 1.5 } },
  { name: "counts-review", path: "KESTREL/counts/#{ID["spot_check"]}/review?filter=variances", crop: "main" },
  { name: "counts-completed", path: "KESTREL/counts/#{ID["last_count"]}/review", crop: "main" }, # the last completed count
  { name: "count-schedules-list", path: "KESTREL/counts/schedules", crop: "main" },
  { name: "counts-often-off", path: "KESTREL/counts", crop: "#often-off" }, # the fast movers the Friday count keeps finding short
  { name: "count-schedules-form", path: "KESTREL/counts/schedules/#{ID["weekly_counts"]}/edit", crop: "main" },
  { name: "counts-offline-page-phone", path: "/offline", tenant: false },
  { name: "counts-offline-toolbar-phone", path: "KESTREL/counts/#{ID["spot_check"]}", crop: "section[aria-label='How to count']",
    step: ->(s) { s.click_on("List") } }, # the list's toolbar: one at a time, the counter shows its own status

  # Ordering and receiving
  { name: "reorder-minimums", path: "KESTREL/items/#{ID["adapter"]}", crop: "#minimums" }, # an adapter low on one van
  { name: "reorder-stock-health", path: "KESTREL/", crop: "section[aria-labelledby='stock-health']" },
  { name: "reorder-suggestions", path: "KESTREL/purchase_orders/reorder", crop: "main" },
  { name: "reorder-shopping-list-phone", path: "HARDWARE/shopping-list", crop: "main" }, # no purchase orders at Demo Hardware Co
  { name: "forecast-usage", path: "KESTREL/items/#{ID["running_out"]}", crop: "#usage", needs: "running_out" }, # a fast mover running out this month
  { name: "forecast-suggested-minimums", path: "KESTREL/suggested_minimums", crop: "main", max: 1100 },
  { name: "forecast-runs-out", path: "KESTREL/items?runs_out=30&sort=runs_out", crop: "main", max: 900, # what runs out this month, soonest first
    step: ->(s) { s.execute_script(<<~JS) } }, # Quantity and Runs out beside the pinned names
      const box = document.querySelector("[role=region][aria-label=Items]"), name = box.querySelector("th.pinned")
      const quantity = [ ...box.querySelectorAll("th") ].find((th) => th.textContent.trim() === "Quantity")
      box.scrollLeft = quantity.getBoundingClientRect().left - name.getBoundingClientRect().right
    JS
  { name: "reorder-from-count", path: "KESTREL/counts/#{ID["last_count"]}/order", crop: "main" }, # the last completed count
  { name: "po-list", path: "KESTREL/purchase_orders", crop: "main" },
  { name: "po-form", path: "KESTREL/purchase_orders/#{ID["po_draft"]}/edit", crop: "main" }, # the first draft
  { name: "po-approval", path: "KESTREL/purchase_orders/#{ID["po_waiting"]}", crop: "main" }, # the first waiting for approval
  { name: "po-receive", path: "KESTREL/purchase_orders/#{ID["po_ordered"]}/receipts/new", crop: "main" }, # an ordered one
  { name: "po-receive-phone", path: "KESTREL/purchase_orders/#{ID["po_ordered"]}/receipts/new", crop: "main section.overflow-x-auto" }, # one line at a time
  { name: "po-put-away", path: "KESTREL/purchase_orders/#{ID["po_put_away"]}", crop: "#put-away", needs: "po_put_away" }, # a delivery in Receiving
  { name: "vendors-list", path: "KESTREL/settings/vendors", crop: "main" },
  { name: "vendors-show", path: "KESTREL/settings/vendors/#{ID["vendor"]}", crop: "main" }, # Northern Filtration Supply
  # A sales import (ADR-068): its columns and where it sold, then the preview below them.
  { name: "sales-import-new", login: "clothing.owner@example.com", path: "/imports", crop: "main form:has(input[name=_method][value=patch])",
    step: ->(s) { s.first("a", text: /square-items/).click; s.assert_selector("h2", text: "Match your columns") } },
  { name: "sales-import-preview", login: "clothing.owner@example.com", path: "/imports", crop: "main section.mt-8",
    step: ->(s) { s.first("a", text: /square-items/).click; s.assert_selector("main section.mt-8") } },

  # Check-outs
  { name: "checkouts-list", path: "KESTREL/checkouts", crop: "main" },
  { name: "checkouts-new", path: "KESTREL/checkouts/new?item_id=#{ID["multimeter"]}", crop: "main" }, # Digital multimeter
  { name: "checkouts-check-in", path: "KESTREL/checkouts/#{ID["chocks_out"]}/returns/new", crop: "main", needs: "chocks_out" }, # wheel chocks, partly returned
  { name: "checkouts-person", path: "KESTREL/people/#{ID["borrower"]}", crop: "main" },

  # Frontline staff
  { name: "crew-home-phone", login: "cafe.crew@example.com", path: "/" },
  { name: "crew-technician-phone", login: "plumbing.tech@example.com", path: "/" },
  { name: "crew-waste-phone", login: "cafe.crew@example.com", path: "/waste", crop: "main",
    step: ->(s) { s.first("a[href*='item_id']", minimum: 0)&.click || s.find("input[name=q]").send_keys("oat") } },
  { name: "crew-deliveries-phone", login: "cafe.crew@example.com", path: "/deliveries", crop: "main" },
  { name: "crew-role-settings", login: "cafe.owner@example.com", path: "/settings/roles/#{ID["cafe_crew"]}/edit", crop: "main" }, # the café's Crew role

  # Scanning and labels
  # A barcode box's scan button opens a scanner head under the box (ADR-083), aimed at a label (out of focus).
  { name: "scanning-barcode-box-phone", camera: true, path: "KESTREL/items/new", crop: ".field:has([data-capture-scanner-target='scanner'])", tall: true,
    step: ->(s) { s.find("button[aria-label='Scan barcode']").click; s.assert_selector("[data-scan='open']"); sleep 1.5 } },
  # The Scan page's scanner after a code that's nothing, with the one before it (a known item) listed under it.
  { name: "scanning-unknown-phone", path: "KESTREL/scan", crop: "main",
    step: lambda { |s|
      [ ID["oil_filter_code"], "NOT-A-REAL-CODE" ].each do |code|
        s.fill_in "Type a code", with: code
        s.click_on "Look up"
      end
      s.assert_selector ".lookup-tape", text: "We don't recognize"
      s.assert_selector ".lookup-earlier", visible: true
    } },
  { name: "scanning-upc-ean", path: "HARDWARE/scan?code=012345678905", crop: "section.card:has(#item_barcode_form)" },
  { name: "labels-location", path: "KESTREL/locations/#{ID["aisle_03"]}", crop: "main", step: ->(s) { s.click_on("Labels", match: :first) } },
  { name: "labels-new", path: "KESTREL/labels/new?#{ID["label_items"]}", crop: "main" },
  { name: "labels-barcode-preview", path: "KESTREL/labels/new?#{ID["label_items"]}", crop: "main aside > .card",
    step: ->(s) { s.find("label", text: /Best for handheld laser scanners/).click } },

  # Reports and alerts
  { name: "reports-index", path: "KESTREL/reports", crop: "main" },
  { name: "reports-audit-log", path: "KESTREL/settings/audit_log", crop: "main", max: 900, # one of the made-up staff
    step: lambda { |s|
      s.find("summary", text: /\AFilters/, match: :first).click
      s.find("select#user_id").find("option", text: "Priya Natarajan").select_option
      s.assert_selector("select#user_id option[selected]", text: "Priya Natarajan")
    } },
  { name: "reports-save-view", path: "KESTREL/reports/usage", crop: "main",
    step: ->(s) { s.find("summary", text: /\AFilters/, match: :first).click; s.find("summary", text: "Save this view").click } },
  { name: "notifications-for-you", path: "KESTREL/notifications", crop: "main" },
  { name: "notifications-attention", path: "KESTREL/notifications", crop: "main", step: ->(s) { s.find("a", text: /\ANeeds attention/).click } },
  { name: "notifications-settings", path: "KESTREL/notification_settings", crop: "main" },

  # Team, security and data
  { name: "team-people", path: "KESTREL/settings/members", crop: "main" },
  { name: "team-invite", path: "KESTREL/settings/members", crop: "main", step: ->(s) { s.click_on("Invite people") } },
  { name: "team-invite-link", path: "KESTREL/settings/invitations/new", crop: "section[aria-labelledby='invite-link-heading']" }, # below the fold on the form
  { name: "team-roles-manager", path: "KESTREL/settings/roles/#{ID["manager"]}/edit", crop: "main" }, # the built-in Manager role
  { name: "security-account", path: "/account", tenant: false, crop: "main" },
  { name: "security-devices", path: "/account/security", tenant: false, max: 330, # two-step, and the first devices
    crop: [ "main section.card-pad:has(+ section.overflow-hidden)", "main section.overflow-hidden" ] },
  { name: "api-settings", path: "KESTREL/settings/developers", crop: "main" },
  { name: "support-access-settings", path: "KESTREL/settings/support_access", crop: "main" },
  { name: "organizations-switcher", path: "KESTREL/", crop: "aside",
    step: ->(s) { s.find("aside details[data-controller='dropdown'] > summary", match: :first).click } },
  { name: "organizations-close", path: "KESTREL/settings",
    crop: [ "main section:has(+ section > h2.text-danger)", "main section:has(> h2.text-danger)" ] },

  # Troubleshooting
  # The Scan page's scanner with camera access blocked: what it says, and Scan from a photo (ADR-083). The browser
  # answers every camera prompt yes, so this page is told no as a browser that blocks it would.
  { name: "camera-blocked-phone", path: "KESTREL/scan", crop: [ ".lookup-device", "[data-lookup-scanner-target='status']" ],
    step: lambda { |s|
      s.execute_script("navigator.mediaDevices.getUserMedia = () => Promise.reject(new DOMException('Permission denied', 'NotAllowedError'))")
      s.find(".head-shutter").click
      s.assert_text("Camera access is blocked")
      s.assert_selector("button", text: /scan from a photo/i)
    } },
  { name: "sync-saved-phone", path: "HARDWARE/counts", step: ->(s) { s.click_on("Full count", match: :first); s.click_on("List") } }, # the status at the top
  { name: "sync-offline-phone", path: "HARDWARE/counts", offline: true, step: ->(s) { s.click_on("Full count", match: :first) } }
].freeze

# Camera prompts are answered yes. The "camera" session also has a pretend
# camera for the scanner's preview, filming one of the app's own barcode
# labels (film_label); the other has none, as on a computer without one.
CHROME = %w[--headless=new --hide-scrollbars --disable-dev-shm-usage --window-size=1440,1000 --force-color-profile=srgb --use-fake-ui-for-media-stream].freeze
CAMERA_FEED = File.join(Dir.tmpdir, "help-shots-camera.y4m")
{ help_shots: false, help_shots_camera: true }.each do |driver, camera|
  Capybara.register_driver(driver) do |app|
    options = Selenium::WebDriver::Chrome::Options.new
    args = CHROME + (camera ? [ "--use-fake-device-for-media-stream", *("--use-file-for-fake-video-capture=#{CAMERA_FEED}" if File.exist?(CAMERA_FEED)) ] : [])
    args.each { |a| options.add_argument(a) }
    Capybara::Selenium::Driver.new(app, browser: :chrome, options:)
  end
end
Capybara.run_server = false
Capybara.app_host = BASE_URL
Capybara.default_max_wait_time = 10

def sign_in(session, email)
  session.driver.browser.manage.delete_all_cookies
  session.visit "/users/sign_in"
  session.fill_in "Email", with: email
  session.fill_in "Password", with: PASSWORD
  session.click_on "Sign in"
  session.assert_no_current_path("/users/sign_in", wait: 10)
  session.execute_script("try { sessionStorage.setItem('dismissed:beta-banner', '1') } catch {}")
end

# The crop's box in CSS pixels, within the page (it may be below the fold);
# several selectors make one box around them all.
def box(session, selectors, max)
  rect = session.evaluate_script(<<~JS, Array(selectors))
    (function (selectors) {
      const rects = selectors.map((s) => document.querySelector(s)?.getBoundingClientRect())
      if (rects.some((r) => !r)) return null
      const left = Math.min(...rects.map((r) => r.left)), top = Math.min(...rects.map((r) => r.top))
      const right = Math.max(...rects.map((r) => r.right)), bottom = Math.max(...rects.map((r) => r.bottom))
      return [left + window.scrollX, top + window.scrollY, right - left, bottom - top]
    })(arguments[0])
  JS
  raise "#{Array(selectors).join(', ')} isn't on #{session.current_url}" unless rect
  x, y, width, height = rect
  pad = Array(selectors) == [ "main" ] ? 0 : 6 # room for a card's shadow; tidy trims the rest to an even margin
  { x: [ x - pad, 0 ].max, y: [ y - pad, 0 ].max, width: width + (2 * pad), height: [ height, max ].min + (2 * pad), scale: 1 }
end

# Trims the page's plain background from around a crop, then puts back an
# even margin of it, so every shot sits the same way in its frame.
def tidy(png)
  background = IO.popen([ "magick", png, "-format", "%[pixel:p{2,2}]", "info:" ], &:read).strip
  system("magick", png, "-fuzz", "2%", "-trim", "+repage", "-bordercolor", background, "-border", "40", png, exception: true)
end

# Wide enough for the guides' column on a sharp screen and the larger view;
# any wider only makes the files bigger.
def shrink(png) = system("magick", png, "-resize", "1600x>", png, exception: true)

# A label printed by the app (its barcode preview), on a steel shelf, made
# into the frames of video the pretend camera plays.
def film_label(session)
  session.visit "/o/kestrel-steel/labels/new?item_ids[]=#{ID["oil_filter"]}"
  session.find("label", text: /Best for handheld laser scanners/).click
  sleep 0.5
  label, frame = File.join(Dir.tmpdir, "help-shots-label.png"), File.join(Dir.tmpdir, "help-shots-frame.png")
  clip = box(session, "[data-label-preview-target='barcode']", 600)
  File.binwrite(label, Base64.decode64(session.driver.browser.execute_cdp("Page.captureScreenshot", format: "png", clip:)["data"]))
  # Out of focus, as when the camera has just opened: a sharp code would be scanned before the shot is taken. On a steel
  # shelf, not a cardboard-coloured one.
  system("magick", "-size", "1280x720", "gradient:#8a939f-#4b535e", "(", label, "-resize", "900x", "-blur", "0x9", "-background", "none", "-rotate", "-3", ")",
         "-gravity", "center", "-composite", frame, exception: true)
  system("ffmpeg", "-loglevel", "error", "-y", "-loop", "1", "-i", frame, "-t", "1", "-r", "10", "-pix_fmt", "yuv420p", CAMERA_FEED, exception: true)
end

def capture(session, shot, png)
  browser = session.driver.browser
  if shot[:crop]
    # A window as tall as the page, so bars fixed to the bottom of the screen
    # stay at the bottom instead of floating over the middle of a long crop.
    size = shot[:name].end_with?("-phone") ? PHONE : DESKTOP
    max = shot[:max] || (shot[:name].end_with?("-phone") ? 844 : 1100)
    clip = box(session, shot[:crop], max)
    if shot[:tall] || clip[:y] + clip[:height] > size[:height]
      tall = [ [ session.evaluate_script("document.documentElement.scrollHeight"), size[:height] ].max, 4000 ].min
      browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: size[:width], height: tall, deviceScaleFactor: 2, mobile: size[:mobile])
      sleep 0.3
      clip = box(session, shot[:crop], max)
    end
    data = browser.execute_cdp("Page.captureScreenshot", format: "png", clip:, captureBeyondViewport: true)["data"]
    File.binwrite(png, Base64.decode64(data))
    tidy(png)
  else
    session.save_screenshot(png)
  end
end

FileUtils.mkdir_p(OUT)
sessions = Hash.new do |all, camera|
  session = Capybara::Session.new(camera ? :help_shots_camera : :help_shots)
  session.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: DARK ? "dark" : "light" } ])
  all[camera] = session
end
signed_in = {}
failed = []
FileUtils.rm_f(CAMERA_FEED)

Dir.mktmpdir do |tmp|
  SHOTS.each do |shot|
    name = shot.fetch(:name)
    next if ONLY && !ONLY.include?(name)
    if shot[:needs] && ID[shot[:needs]].nil?
      warn "#{name}: skipped, the demo data has no #{shot[:needs].tr("_", " ")} (see script/help_screenshot_ids.rb)"
      next
    end
    size = name.end_with?("-phone") ? PHONE : DESKTOP
    if shot[:camera] && !sessions.key?(true)
      base = sessions[false]
      base.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 1280, height: 800, deviceScaleFactor: 2, mobile: false)
      sign_in(base, DEMO) unless signed_in[base] == DEMO
      signed_in[base] = DEMO
      film_label(base)
    end
    session = sessions[shot[:camera] == true]
    browser = session.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: size[:width], height: size[:height], deviceScaleFactor: 2, mobile: size[:mobile])
    # A phone is a touch screen, which is what starts counting and receiving one at a time.
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: size[:mobile], maxTouchPoints: size[:mobile] ? 5 : 1)
    login = shot.fetch(:login, DEMO)
    if signed_in[session] != login
      sign_in(session, login)
      signed_in[session] = login
    end
    path = shot.fetch(:path)
    target = path.sub("KESTREL/", "/o/kestrel-steel/").sub("HARDWARE/", "/o/demo-hardware-co/")
    unless target.start_with?("/o/") || shot[:tenant] == false
      session.visit "/" unless session.current_url[%r{/o/[^/]+}]
      target = "#{session.current_url[%r{/o/[^/]+}]}#{path}"
    end
    begin
      # A phone remembers List if a shot chose it; each shot starts as a phone or computer opens it.
      session.execute_script("try { Object.keys(localStorage).filter(k => /^magpie:(count|walk)-mode/.test(k)).forEach(k => localStorage.removeItem(k)) } catch {}")
      session.visit target
      shot[:step]&.call(session)
      if shot[:offline]
        browser.execute_cdp("Network.enable")
        browser.execute_cdp("Network.emulateNetworkConditions", offline: true, latency: 0, downloadThroughput: -1, uploadThroughput: -1)
        sleep 1.5
      end
      sleep 0.8
      session.execute_script("document.getElementById('flash')?.remove(); document.querySelectorAll('[data-toast-message]').forEach((t) => t.remove()); window.scrollTo(0, 0)")
      png = File.join(tmp, "#{name}.png")
      capture(session, shot, png)
      shrink(png)
      file = "#{name}#{'-dark' if DARK}.webp"
      system("cwebp", "-quiet", "-q", "80", png, "-o", File.join(OUT, file), exception: true)
      puts file
    rescue StandardError => e
      failed << "#{name}: #{e.class}: #{e.message.lines.first&.strip}"
      warn "FAILED #{failed.last}"
    ensure
      browser&.execute_cdp("Network.emulateNetworkConditions", offline: false, latency: 0, downloadThroughput: -1, uploadThroughput: -1) if shot[:offline]
    end
  end
end

abort "\n#{failed.size} failed:\n#{failed.join("\n")}" if failed.any?
