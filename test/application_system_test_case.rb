require "test_helper"

# Chrome 158 rejects Storage.clearDataForOrigin with origin "*", which
# Capybara 3.40 (the latest) sends when resetting between tests; every system
# test then errors with "* is not a valid URL". Clear the test server's own
# origin instead. Remove once Capybara stops sending "*".
#
# Capybara clears cookies and local storage between tests but not IndexedDB, where the offline outboxes live, so a
# change one test left unsent reached the next test's Sign out ("1 change made on this device hasn't been sent yet",
# release 2.0.0's CI). Each test starts with an empty device. Keep this when the "*" part goes.
module ChromeStorageResetFix
  def execute_cdp(cmd, **params)
    if cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"
      origin = Capybara.current_session.server&.base_url or return
      return super(cmd, **params, origin:, storageTypes: [ params[:storageTypes], "indexeddb" ].compact.join(","))
    end
    super
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageResetFix)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |options|
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--use-fake-ui-for-media-stream") # camera permission prompts auto-answered
    # Light, whatever the computer's appearance: on a Mac that turns dark in the evening, headless Chrome follows it.
    # Tests that want dark mode emulate it (Emulation.setEmulatedMedia) or set the user's theme.
    options.add_argument("--blink-settings=preferredColorScheme=1")
  end

  # One browser at a time. test_helper parallelizes past 50 tests, and the
  # browser suite crossing 50 started ten Chromes and ten servers at once:
  # submits timed out all over the suite. (CI runs it apart from `bin/rails test`.)
  parallelize(workers: 1)

  include Warden::Test::Helpers

  # The test server, with a switch that drops its connections for the offline tests (OfflineNetwork).
  Capybara.app = OfflineNetwork.app

  # login_as signs in whichever request reaches Warden next. The browser's own
  # requests (the service worker checking for an update, the manifest, the
  # offline page) can get there before the page does and take the sign-in,
  # leaving the test on the sign-in page. Warden skips "asset" paths.
  [ %r{\A/service-worker\.js\z}, %r{(\A|/)manifest\.json\z}, %r{\A/offline\z} ].each do |path|
    Warden.asset_paths << path unless Warden.asset_paths.include?(path)
  end

  # A test that fails before its first request would otherwise leave its
  # queued sign-in for the next test.
  teardown { Warden.test_reset! }

  def sign_in_as(user)
    login_as(user, scope: :user)
  end

  # Chooses from a dropdown by its label. Past 10 options it's a searchable
  # list (searchable_select_controller) over a hidden select, which Capybara's
  # select can't reach: search it and click the option, as a person would.
  def pick(option, from:)
    select = find_field(from, visible: :all)
    return select.select(option) if select.all("option", visible: :all).size <= 10

    select.find(:xpath, "following-sibling::button[contains(@class, 'select-trigger')][1]").click
    within(".select-pop:popover-open") do
      find("input[type=search]").send_keys(option)
      find("[role=option]", text: option, match: :prefer_exact).click
    end
  end

  def in_org(org, path = "/") = "/o/#{org.slug}#{path}"

  # A phone-sized viewport. Resizing the window isn't enough: headless Chrome on macOS won't make a window narrower
  # than 500px, so resize_to(320, …) quietly tested 500px on a Mac and the real width only in CI (Linux). Emulating
  # the viewport gives the same width everywhere, scrollbar included. The browser is shared with the tests that
  # follow, so pair it with reset_viewport in an ensure or teardown.
  def viewport(width, height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: false)
  end

  def reset_viewport
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  # Whether the page scrolls sideways once it has settled (WCAG 1.4.10 reflow): nil, or how far and the innermost
  # element past the edge. A page measured as it loads can be wider for a moment (an item's page by 18px at 320px,
  # once on CI, and never again in a page of its own), so a page that's too wide is measured again for up to two
  # seconds before it counts.
  def sideways_overflow
    overflow = nil
    page.document.synchronize(2) do
      overflow = page.evaluate_script(<<~JS)
        (() => {
          const edge = document.documentElement.clientWidth, by = document.documentElement.scrollWidth - edge
          if (by <= 0) return null
          const past = Array.from(document.body.querySelectorAll("*")).filter(e => e.getBoundingClientRect().right > edge + 0.5)
          const inner = past.find(e => !past.some(other => other !== e && e.contains(other)))
          const name = inner ? inner.tagName.toLowerCase() + (inner.id ? `#${inner.id}` : "") + (typeof inner.className === "string" && inner.className.trim() ? "." + inner.className.trim().split(/\s+/).slice(0, 3).join(".") : "") : "?"
          return `${by}px, ${name}`
        })()
      JS
      raise Capybara::ExpectationNotMet, overflow if overflow
    end
    nil
  rescue Capybara::ExpectationNotMet
    overflow
  end
end
