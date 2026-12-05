# Going offline in a system test (ADR-047, ADR-048). Two switches: Chrome's network emulation covers the page, but
# not the service worker's own requests, so the test server also drops every connection, the way an unreachable
# server would. A weak signal (ADR-054) is the server taking its time over pages.
module OfflineNetwork
  class Unplug
    class << self
      attr_accessor :on, :delay
      def waiting = @waiting ||= Concurrent::AtomicFixnum.new
    end

    def initialize(app) = @app = app

    def call(env)
      if self.class.on
        env["rack.hijack"].call.close
        return [ -1, {}, [] ]
      end
      return @app.call(env) unless self.class.delay && env["HTTP_ACCEPT"].to_s.include?("text/html")
      self.class.waiting.increment
      begin
        sleep self.class.delay
        @app.call(env)
      ensure
        self.class.waiting.decrement
      end
    end
  end

  # A service worker outlives its test: it can still be fetching the last test's screens when the next test starts,
  # and login_as signs in whichever request reaches Warden first (ApplicationSystemTestCase), so one of those took the
  # next test's sign-in. A request for an organization that's gone (its test is over) is turned away before Warden.
  class Leftovers
    def initialize(app) = @app = app

    def call(env)
      slug = env["PATH_INFO"].to_s[TenantPath::PATTERN, 1]
      return [ 404, {}, [] ] if slug && !Rails.application.executor.wrap { Organization.exists?(slug:) }
      @app.call(env)
    end
  end

  # Every system test's server goes through them (ApplicationSystemTestCase): one server and one browser session,
  # whichever tests go offline. Kept out of backtraces, so error pages show the same trace as without it.
  def self.app = @app ||= Unplug.new(Leftovers.new(Capybara.app))
  Rails.backtrace_cleaner.add_silencer { |line| line.include?("test/support/offline_network.rb") }

  def self.included(base)
    base.teardown { go_online if Unplug.on }
    base.teardown { strong_signal if Unplug.delay }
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

  # Pages take `seconds` to arrive; everything else (assets, syncing) as usual.
  def weak_signal(seconds)
    Unplug.delay = seconds
  end

  # Waits for pages already on their way, so none arrives once the test's data is gone.
  def strong_signal
    Unplug.delay = nil
    Timeout.timeout(30) { sleep 0.1 until Unplug.waiting.value.zero? }
  end
end
