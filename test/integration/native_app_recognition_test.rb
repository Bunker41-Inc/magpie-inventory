require "test_helper"

# Android's web view sends its service worker's requests without the app's user agent: the cookie the app sets in its
# web view recognises them as the app's.
class NativeAppRecognitionTest < ActionDispatch::IntegrationTest
  # The Android app's web view's service worker.
  WORKER = { "User-Agent" => "Mozilla/5.0 (Linux; Android 16; Pixel 7; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 " \
                             "Chrome/133.0.6943.137 Mobile Safari/537.36" }.freeze
  CHROME = { "User-Agent" => "Mozilla/5.0 (Linux; Android 16; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 " \
                             "Mobile Safari/537.36" }.freeze

  setup do
    @org, @user, = setup_org
    sign_in @user
  end

  test "the service worker's requests with the app's cookie get the app's pages" do
    get "/o/#{@org.slug}/items", headers: WORKER
    assert_select "body.native", count: 0

    cookies[NativeAppRecognition::COOKIE] = "1"
    get "/o/#{@org.slug}/items", headers: WORKER
    assert_select "body.native"
    assert_select "title", text: /\A[^·]+\z/, count: 1
    assert controller.send(:native_app?)
  end

  test "the cookie counts only from an Android web view" do
    cookies[NativeAppRecognition::COOKIE] = "1"
    get "/o/#{@org.slug}/items", headers: CHROME
    assert_select "body.native", count: 0
    get "/o/#{@org.slug}/items"
    assert_select "body.native", count: 0
  end
end
