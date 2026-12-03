# Server-side record of a sign-in. The browser session holds only a random
# token; revoking the row signs that device out on its next request.
class UserSession < ApplicationRecord
  TOUCH_INTERVAL = 5.minutes

  belongs_to :user

  scope :active, -> { where(revoked_at: nil) }

  attr_reader :token

  def self.start!(user, request: nil, platform: nil)
    token = SecureToken.generate
    session = create!(
      user:, token_digest: SecureToken.digest(token), last_seen_at: Time.current,
      ip_address: (request&.remote_ip unless user.demo?), user_agent: request&.user_agent.to_s.first(500), platform:
    )
    session.instance_variable_set(:@token, token)
    session
  end

  def self.find_active_by_token(token)
    active.find_by(token_digest: SecureToken.digest(token)) if token.present?
  end

  def revoke! = update!(revoked_at: Time.current)
  def revoked? = revoked_at.present?

  def touch_if_stale!
    update_column(:last_seen_at, Time.current) if last_seen_at.nil? || last_seen_at < TOUCH_INTERVAL.ago
  end

  def device_description = self.class.describe_device(user_agent)

  # "Chrome on macOS", "Magpie app on iPhone": also used by the audit log.
  def self.describe_device(user_agent)
    ua = user_agent.to_s
    browser = ua[/(Edg|Chrome|Firefox|Safari)\//, 1]&.then { |b| b == "Edg" ? "Edge" : b }
    os = ua[/(iPhone|iPad|Android|Mac OS X|Windows|Linux)/, 1]&.then { |o| o == "Mac OS X" ? "macOS" : o }
    native = ua.include?("Hotwire Native") ? "#{Brand.short_name} app" : nil
    [ native || browser || "Browser", os ].compact.join(" on ")
  end
end
