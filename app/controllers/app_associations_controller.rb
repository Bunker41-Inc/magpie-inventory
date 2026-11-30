# Universal Links (iOS) and App Links (Android) verification files.
# Configure APPLE_APP_IDS (comma-separated "TEAMID.bundle.id") and
# ANDROID_APP_PACKAGE + ANDROID_CERT_SHA256 (comma-separated fingerprints).
class AppAssociationsController < ActionController::API
  def apple
    app_ids = ENV.fetch("APPLE_APP_IDS", "").split(",").map(&:strip).compact_blank
    expires_in 1.hour, public: true
    render json: {
      applinks: { details: app_ids.map { |id| { appIDs: [ id ], components: [ { "/": "/s/*" }, { "/": "/o/*" } ] } } },
      webcredentials: { apps: app_ids }
    }
  end

  def android
    package = ENV["ANDROID_APP_PACKAGE"].presence
    fingerprints = ENV.fetch("ANDROID_CERT_SHA256", "").split(",").map(&:strip).compact_blank
    expires_in 1.hour, public: true
    render json: package ? [ { relation: [ "delegate_permission/common.handle_all_urls" ],
                               target: { namespace: "android_app", package_name: package, sha256_cert_fingerprints: fingerprints } } ] : []
  end
end
