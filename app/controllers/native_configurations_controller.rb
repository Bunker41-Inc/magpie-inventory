# Hotwire Native path configuration (fetched by the iOS/Android shells).
# Rules decide how URLs are presented natively; business logic stays in Rails.
class NativeConfigurationsController < ActionController::API
  def show
    platform = params[:platform_v1].to_s.delete_suffix(".json").delete_suffix("_v1").presence_in(%w[ios android]) || "ios"
    expires_in 5.minutes, public: true
    render json: {
      settings: { feature_flags: [], brand: { name: Brand.name, theme_color: Brand.theme_color } },
      rules: [
        { patterns: [ ".*" ], properties: { context: "default", pull_to_refresh_enabled: true } },
        { patterns: [ "/new$", "/edit$", "/adjustments/new", "/transfers/new", "/categories/new" ],
          properties: { context: "modal", pull_to_refresh_enabled: false } },
        { patterns: [ "/counts/\\d+$" ], properties: { pull_to_refresh_enabled: false } },
        { patterns: [ "/users/sign_in", "/users/sign_up" ], properties: { context: "default", presentation: "replace_root" } },
        { patterns: [ "/scan$" ], properties: { context: "modal" } },
        # The Scan page opened by the iPhone app's Scan tab (build 33 on, ADR-081): on the tab you're on, not a modal, so
        # the Scan tab stays in view and pulls its trigger, and without pull-to-refresh, so a drag isn't a reload.
        # Rules see the query string, so the older builds' /go/scan (no ?open=1) stays a modal.
        { patterns: [ "/scan\\?open=1$" ], properties: { context: "default", pull_to_refresh_enabled: false } }
      ],
      platform:
    }
  end
end
