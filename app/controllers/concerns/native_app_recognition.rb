# Recognises the Android app's requests that come through its web view's service worker. Hotwire Native puts "Hotwire
# Native" in the web view's user agent, but Android's web view sends the worker's requests with the plain web view one,
# so pages and Turbo visits fetched through the worker (pwa/service-worker.js) came back as a browser's: the web's tab
# bar under the app's, its back links, titles ending "· Magpie". The app sets this cookie in its web view at launch
# (MagpieApplication), and the worker's requests carry it. It counts only from an Android web view ("; wv)" in the user
# agent); no browser has the app's cookies.
module NativeAppRecognition
  extend ActiveSupport::Concern

  COOKIE = "native_app".freeze

  def hotwire_native_app?
    return @hotwire_native_app if defined?(@hotwire_native_app)
    @hotwire_native_app = super || (cookies[COOKIE] == "1" && request.user_agent.to_s.include?("; wv)"))
  end
end
