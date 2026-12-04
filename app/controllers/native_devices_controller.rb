# Issues a device token to the native app from inside a signed-in web session
# (via the Hotwire Native bridge). The app never sees a password; the token is
# organization-scoped, limited to the scopes offline work needs, expires, and
# is listed (and revocable) under Account › Security.
class NativeDevicesController < ApplicationController
  DEVICE_SCOPES = %w[read stock counts sync].freeze
  # Per person, or per address for the demo account, which everyone shares (ADR-046).
  rate_limit to: 20, within: 1.hour, by: -> { current_user.demo? ? "demo:#{request.remote_ip}" : current_user.id }

  def create
    device_id = params.require(:device_id).to_s.first(100)
    current_organization.api_tokens.where(user: current_user, device_id:, kind: "device").active.update_all(revoked_at: Time.current)
    token = ApiToken.issue!(organization: current_organization, user: current_user, kind: "device", scopes: DEVICE_SCOPES,
                            name: "#{params[:device_name].presence || 'Mobile device'} (#{params[:platform]})".first(100),
                            expires_at: 90.days.from_now)
    token.update!(device_id:, device_name: params[:device_name].to_s.first(100), platform: params[:platform].to_s.first(20),
                  app_version: params[:app_version].to_s.first(20))
    AuditEvent.record("device.registered", auditable: token, data: { device_id:, platform: params[:platform] })
    render json: { token: token.token, expires_at: token.expires_at.iso8601, organization: current_organization.slug,
                   api_base: "/api/v1", scopes: token.scopes }
  end
end
