require "application_system_test_case"

# Camera scanning on the web and in the PWA. Chrome's fake camera shows a
# Code 128 label for MAG-4417 (test/fixtures/files/camera/barcode.y4m, drawn
# with Barcodes::Code128 and converted with ffmpeg -pix_fmt yuv420p).
class CameraScanningTest < ApplicationSystemTestCase
  CAMERA_FEED = Rails.root.join("test/fixtures/files/camera/barcode.y4m").to_s

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ], options: { name: :camera_chrome } do |options|
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--use-fake-ui-for-media-stream")
    options.add_argument("--use-fake-device-for-media-stream")
    options.add_argument("--use-file-for-fake-video-capture=#{CAMERA_FEED}")
  end

  # iPhone Safari has no BarcodeDetector, so it scans with ZXing, and a camera
  # stream can report a size of 0×0 for a moment after it starts playing.
  LIKE_IPHONE_SAFARI = <<~JS
    (() => {
      delete window.BarcodeDetector
      const media = HTMLMediaElement.prototype
      const source = Object.getOwnPropertyDescriptor(media, "srcObject")
      Object.defineProperty(media, "srcObject", {
        configurable: true,
        get() { return source.get.call(this) },
        set(value) { this.attachedAt = performance.now(); source.set.call(this, value) }
      })
      for (const key of ["videoWidth", "videoHeight"]) {
        const size = Object.getOwnPropertyDescriptor(HTMLVideoElement.prototype, key)
        Object.defineProperty(HTMLVideoElement.prototype, key, {
          configurable: true,
          get() { return performance.now() - (this.attachedAt || 0) < 1000 ? 0 : size.get.call(this) }
        })
      }
    })()
  JS

  setup do
    @org, @user, = setup_org
    @item = create_item(@org, name: "Gloves", sku: "MAG-4417")
    sign_in_as @user
  end

  def like_an_iphone = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: LIKE_IPHONE_SAFARI)

  def open_scanner
    visit in_org(@org, "/search")
    find("button[aria-label=Scan]").click
  end

  def camera_on? = evaluate_script("!!document.querySelector('[data-scanner-target=video]').srcObject?.active")

  def switch_apps(away:)
    execute_script(<<~JS)
      Object.defineProperty(document, "hidden", { configurable: true, get: () => #{away} })
      document.dispatchEvent(new Event("visibilitychange"))
    JS
  end

  test "on an iPhone, the preview stays live and the label opens the item" do
    like_an_iphone
    open_scanner

    assert_current_path in_org(@org, "/items/#{@item.id}"), wait: 10
    assert_selector "h1", text: "Gloves"
  end

  test "with the browser's own barcode detector, where it has one, the label opens the item" do
    open_scanner

    assert_current_path in_org(@org, "/items/#{@item.id}"), wait: 10
  end

  # The native apps' Scan tab: their scanner hands the code to the web page
  # (native/ios/Magpie/Scanner/ScanHandoff.swift) once the controller is ready.
  test "a code from the native scanner opens the item; an unknown one offers to scan again natively" do
    visit in_org(@org, "/scan")
    assert_selector "body[data-scanner-ready]"
    execute_script("window.MagpieNative = { scan: (options) => { window.nativeScan = options } }")
    hand_off = ->(code) { execute_script("window.dispatchEvent(new CustomEvent('scanner:external', { detail: { code: '#{code}', symbology: 'code_128', mode: 'lookup' } }))") }

    hand_off.("NOPE-1")
    assert_text "We don't recognize NOPE-1"
    assert_no_selector "[data-scanner-target=preview]", visible: true # no camera box without a camera
    click_on "Scan again"
    assert_no_selector "dialog[open]"
    assert_equal({ "mode" => "lookup", "continuous" => false }, evaluate_script("window.nativeScan"))

    hand_off.("MAG-4417")
    assert_current_path in_org(@org, "/items/#{@item.id}"), wait: 10
  end

  test "leaving the app releases the camera; coming back turns it on again" do
    @item.update!(sku: "MAG-0000")
    like_an_iphone
    open_scanner
    assert_text "We don't recognize MAG-4417", wait: 10
    assert camera_on?

    switch_apps(away: true)
    assert_not camera_on?, "the camera is released while the app is in the background"
    @item.update!(sku: "MAG-4417")

    switch_apps(away: false)
    assert_current_path in_org(@org, "/items/#{@item.id}"), wait: 10
  end
end
