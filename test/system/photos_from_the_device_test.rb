require "application_system_test_case"

# The iPhone app's web view fetched a list's photos from the server again every time someone went back to it, though
# the server lets it keep them a year (ADR-087). So the service worker keeps photos and answers them from the device
# (ADR-088). Chrome reuses its own copies anyway, so these ask the worker directly, as the app's web view does.
class PhotosFromTheDeviceTest < ApplicationSystemTestCase
  setup do
    @org, @user, @owner = setup_org
    @items = 3.times.map do |n|
      create_item(@org, name: "Thing #{n}").tap do |item|
        item.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "icon.png", content_type: "image/png")
      end
    end
    perform_enqueued_jobs(only: ActiveStorage::TransformJob)
    sign_in_as @user
    # Run by the worker before any photo is shown, so the list's come through it.
    visit "/account"
    page.document.synchronize { raise Capybara::ExpectationNotMet, "no service worker yet" unless page.evaluate_script("!!navigator.serviceWorker.controller") }
    # Photos an earlier test kept: between tests the browser loses its cookies and databases, not the worker's caches.
    page.evaluate_async_script("caches.delete('photos-v1').then(() => arguments[0]())")
  end

  test "a list's photos are kept on the device and shown from there, without asking the server" do
    visit list
    wait_for_thumbs(3)
    wait_for_kept_photos(3)

    thumbs = page.evaluate_script("[...new Set([...document.querySelectorAll('img[src*=\"variant=thumb\"]')].map(i => i.src))]")
    answers = nil
    asked = photo_requests { answers = thumbs.map { |src| fetch(src) } }
    assert_empty asked, "the server was asked again"
    assert_equal [ "200 image/webp" ] * 3, answers
  end

  test "a full-size photo isn't kept, and signing out takes the kept ones off the device" do
    visit list
    wait_for_thumbs(3)
    wait_for_kept_photos(3)
    original = file_path(@items[0].photos.first.blob.signed_id, script_name: "/o/#{@org.slug}")
    assert_equal "200 image/png", fetch(original)
    assert_equal 3, kept_photos

    visit "/account"
    # Signing out asks first when it can't count the unsent changes within 2 seconds, as a busy CI runner sometimes
    # can't, and then clearing the device can take 2 more. That question is sign_out_test's; here it's answered yes.
    page.execute_script("window.confirm = () => true")
    first("form[data-controller='sign-out'] button").click
    assert_current_path "/users/sign_in", wait: 6
    assert_equal 0, kept_photos

    # Signed out, a photo's address leads to the sign-in page, which isn't kept as the photo.
    thumb = file_path(@items[0].photos.first.blob.signed_id, variant: "thumb", script_name: "/o/#{@org.slug}")
    assert_match(/text\/html/, fetch(thumb))
    assert_equal 0, kept_photos
  end

  private

  # Only these three: the organization's other items would push their photos below the fold, where they don't load.
  def list = in_org(@org, "/items?q=Thing")

  def wait_for_thumbs(count)
    script = "[...document.querySelectorAll('img[src*=\"variant=thumb\"]')].filter(i => i.checkVisibility() && i.complete && i.naturalWidth > 0).length"
    page.document.synchronize { raise Capybara::ExpectationNotMet, "thumbnails not shown" unless page.evaluate_script(script) >= count }
  end

  # The worker answers a photo first and keeps it afterwards, so a photo can be on screen before it's kept.
  def wait_for_kept_photos(count)
    page.document.synchronize { raise Capybara::ExpectationNotMet, "photos not kept" unless kept_photos == count }
  end

  def kept_photos = page.evaluate_async_script("caches.open('photos-v1').then(c => c.keys()).then(k => arguments[0](k.length), () => arguments[0](-1))")

  # Past the browser's own cache, as the iPhone app's web view went: the worker, or else the server.
  def fetch(url)
    page.evaluate_async_script(<<~JS, url)
      fetch(arguments[0], { cache: "no-store" })
        .then(r => arguments[1](`${r.status} ${r.headers.get("Content-Type")}`), e => arguments[1](String(e)))
    JS
  end

  # The sizes the server was asked for while the block ran.
  def photo_requests
    asked = []
    subscriber = ActiveSupport::Notifications.subscribe("process_action.action_controller") do |*, payload|
      asked << payload[:params]["variant"] if payload[:controller] == "AttachmentsController"
    end
    yield
    sleep 0.3 # a request still on its way
    asked
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end
end
