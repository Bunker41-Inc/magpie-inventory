# Going offline in a system test (ADR-047, ADR-048). Two switches: Chrome's network emulation covers the page, but
# not the service worker's own requests, so the test server also drops every connection, the way an unreachable
# server would.
module OfflineNetwork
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

  # Every system test's server goes through it (ApplicationSystemTestCase): one server and one browser session,
  # whichever tests go offline. Kept out of backtraces, so error pages show the same trace as without it.
  def self.app = @app ||= Unplug.new(Capybara.app)
  Rails.backtrace_cleaner.add_silencer { |line| line.include?("test/support/offline_network.rb") }

  def self.included(base)
    base.teardown { go_online if Unplug.on }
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
