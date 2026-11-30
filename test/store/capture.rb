require "application_system_test_case"

# Captures the app screens used in the store screenshots. Not part of the test
# suite (no _test.rb suffix): `bin/rails brand:store` runs it, then frames the
# captures with captions (BrandAssets::Store). The data is the sample
# workspace's, plus a teammate's counts so there is something to review. Pages
# are requested the way the native apps request them, so each capture is what
# the app's web view shows (the apps add their own navigation and tab bars).
class StoreCapture < ApplicationSystemTestCase
  OUT = Rails.root.join("tmp/store/screens")
  WEBKIT = "AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"
  DEVICES = {
    "iphone" => { width: 430, height: 932, scale: 3, agent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) #{WEBKIT} Magpie iOS/1.0.0; Hotwire Native iOS; Turbo Native iOS" },
    "ipad" => { width: 1024, height: 1366, scale: 2, agent: "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) #{WEBKIT} Magpie iOS/1.0.0; Hotwire Native iOS; Turbo Native iOS" },
    "android" => { width: 360, height: 640, scale: 3, agent: "Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36 Magpie Android/1.0.0; Hotwire Native Android; Turbo Native Android" }
  }.freeze

  setup do
    @owner = create_user(name: "Jordan Lee")
    @org = Organizations::SampleData.create_for(@owner)
    # The sample-workspace notice is for people exploring the app, not for
    # store listings.
    @org.update!(name: "Demo Hardware Co", demo: false)
    @membership = @owner.membership_for(@org)
    @full = @org.stock_counts.find_by!(name: "Full count")
    @shop = @org.stock_counts.find_by!(name: "Shop count")
    @org.count_templates.create!(name: "Weekly shelf check", frequency: "weekly", interval: 1, next_run_on: Date.current + 3, created_by: @owner)
    count_with_a_teammate
  end

  test "capture" do
    FileUtils.rm_rf(OUT)
    each_device do |device|
      capture device, "counting", "/counts/#{@full.to_param}"
      capture device, "new-codes", "/counts/#{@full.to_param}", scroll_to: "#found-codes"
      capture device, "accuracy", "/counts/#{@shop.to_param}/review"
      capture device, "home", "/"
      capture device, "items", "/items"
    end
    Counts::FoundCodes.create_item!(count: @full, actor: @membership, value: "SAMPLE-0001", name: "Door hinges 3in")
    Counts::Workflow.submit!(count: @full.reload, actor: @membership)
    each_device { |device| capture device, "review", "/counts/#{@full.to_param}/review" }
    assert_equal DEVICES.size * 6, Dir[OUT.join("*/*.png")].size
  end

  private

  # A teammate counts the van while the owner finishes the shop, each finding
  # one difference.
  def count_with_a_teammate
    sam = create_user(name: "Sam Rivera")
    teammate = @org.memberships.create!(user: sam, role: @org.roles.find_by!(key: "member"))
    record = lambda do |actor, line, quantity|
      Counts::RecordEntry.call(count: @full, actor:, client_uuid: "store-#{line.id}", line:, quantity: quantity.to_s, mode: "set")
    end
    @full.lines.joins(:location, :item).where(locations: { name: "Truck 1" }).order(:id).each do |line|
      record.(teammate, line, line.item.name.start_with?("Claw hammer") ? line.expected_quantity - 1 : line.expected_quantity)
    end
    glasses = @full.lines.joins(:item).find_by!(items: { name: "Safety glasses" })
    record.(@membership, glasses, glasses.expected_quantity - 2)
  end

  def each_device
    DEVICES.each do |device, spec|
      driver = :"store_#{device}"
      Capybara.register_driver(driver) do |app|
        options = Selenium::WebDriver::Chrome::Options.new
        # The user agent as a launch flag: an emulation override reaches the
        # page's own requests but not every navigation.
        [ "--headless=new", "--disable-dev-shm-usage", "--hide-scrollbars", "--user-agent=#{spec[:agent]}" ].each { options.add_argument(it) }
        options.add_emulation(device_metrics: { width: spec[:width], height: spec[:height], pixelRatio: spec[:scale], touch: true }, user_agent: spec[:agent])
        Capybara::Selenium::Driver.new(app, browser: :chrome, options:)
      end
      Capybara.using_driver(driver) do
        sign_in_as @owner
        yield device
      ensure
        Capybara.current_session.quit
      end
    end
  end

  def capture(device, name, path, scroll_to: nil)
    visit "/o/#{@org.slug}#{path}"
    assert_selector "body.native main"
    page.execute_script(<<~JS)
      const style = document.createElement("style");
      style.textContent = "*, *::before, *::after { animation: none !important; transition: none !important; caret-color: transparent !important; }";
      document.head.append(style);
      document.activeElement?.blur();
    JS
    # Scrolls the element to just below the count page's sticky scan toolbar.
    page.execute_script(<<~JS, scroll_to) if scroll_to
      const bar = document.querySelector("[aria-label=Scanning]")?.getBoundingClientRect().height || 0;
      const top = document.querySelector(arguments[0]).getBoundingClientRect().top + window.scrollY;
      window.scrollTo(0, top - bar - 20);
    JS
    page.evaluate_async_script("document.fonts.ready.then(() => requestAnimationFrame(() => requestAnimationFrame(arguments[0])))")
    png = Base64.decode64(page.driver.browser.execute_cdp("Page.captureScreenshot", format: "png")["data"])
    FileUtils.mkdir_p(OUT.join(device))
    File.binwrite(OUT.join(device, "#{name}.png"), png)
  end
end
