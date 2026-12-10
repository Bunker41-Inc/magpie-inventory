# Makes the pictures a link to a public page shows in a chat, a post or an email (ADR-084): one 1200 × 630 PNG per
# Marketing.share_cards entry, drawn with the app's own styles and real screenshots, into app/assets/images/share.
# Run it after the cards' words or the marketing screenshots change, then commit the pictures:
#
#   bin/rails tailwindcss:build && bin/rails runner script/share_cards.rb
#   ONLY=home,compare bin/rails runner script/share_cards.rb
#
# Needs Chrome and ImageMagick 7 (brew install imagemagick).
require "capybara"
require "selenium-webdriver"
require "base64"
require "tmpdir"

OUT = Rails.root.join("app/assets/images/share")
ONLY = ENV["ONLY"]&.split(",")
WIDTH, HEIGHT = 1200, 630

system("which", "magick", out: File::NULL) or abort "ImageMagick 7 is required (brew install imagemagick)"

Capybara.register_driver(:share_cards) do |app|
  options = Selenium::WebDriver::Chrome::Options.new(args: %W[--headless=new --hide-scrollbars --force-color-profile=srgb
                                                              --force-device-scale-factor=1 --window-size=#{WIDTH},#{HEIGHT}])
  Capybara::Selenium::Driver.new(app, browser: :chrome, options:)
end
Capybara.server = :puma, { Silent: true }

session = Capybara::Session.new(:share_cards, Rails.application)
browser = session.driver.browser
browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: WIDTH, height: HEIGHT, deviceScaleFactor: 1, mobile: false)
browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: "light" } ])

FileUtils.mkdir_p(OUT)
cards = Marketing.share_cards.select { |card| ONLY.nil? || ONLY.include?(card.key) }
abort "No cards match ONLY=#{ENV['ONLY']}" if cards.empty?

Dir.mktmpdir do |dir|
  cards.each do |card|
    session.visit("/share-cards/#{card.key}")
    session.assert_selector("[data-share-card='#{card.key}']")
    # Every picture decoded and the fonts ready, so nothing is captured half-drawn.
    session.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1]
      Promise.all([...document.images].map(image => image.decode().catch(() => {}))).then(() => document.fonts.ready).then(() => done())
    JS
    shot = browser.execute_cdp("Page.captureScreenshot", format: "png", clip: { x: 0, y: 0, width: WIDTH, height: HEIGHT, scale: 1 })
    raw = File.join(dir, "#{card.key}.png")
    File.binwrite(raw, Base64.decode64(shot.fetch("data")))
    path = OUT.join("#{card.key}.png")
    system("magick", raw, "-strip", "-define", "png:compression-level=9", "-define", "png:compression-filter=5", path.to_s, exception: true)
    puts format("%-30s %4d KB", path.relative_path_from(Rails.root), (path.size / 1024.0).round)
  end
end
session.quit
