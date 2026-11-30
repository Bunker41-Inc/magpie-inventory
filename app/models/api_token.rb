# Scoped, revocable bearer tokens for the JSON API, native apps and offline sync.
class ApiToken < ApplicationRecord
  include TenantScoped

  SCOPES = {
    "read" => "Read items, locations, stock and reports",
    "write" => "Create and update items and locations",
    "stock" => "Post stock adjustments and moves",
    "counts" => "Record stock count entries",
    "sync" => "Offline synchronization"
  }.freeze
  PREFIX = "mgp_"

  belongs_to :user

  validates :name, presence: true, length: { maximum: 100 }
  validates :kind, inclusion: { in: %w[personal device integration] }
  validate :scopes_are_known

  scope :active, -> { where(revoked_at: nil).where("expires_at IS NULL OR expires_at > ?", Time.current) }

  attr_reader :token

  def self.issue!(organization:, user:, name:, scopes:, kind: "personal", expires_at: nil)
    secret = PREFIX + SecureToken.generate(32)
    record = create!(organization:, user:, name:, scopes:, kind:, expires_at:,
                     token_digest: SecureToken.digest(secret), token_prefix: secret.first(12))
    record.instance_variable_set(:@token, secret)
    record
  end

  def self.authenticate(secret)
    return nil unless secret.to_s.start_with?(PREFIX)
    token = active.find_by(token_digest: SecureToken.digest(secret))
    return nil unless token
    membership = token.membership
    return nil unless membership&.active?
    token.update_column(:last_used_at, Time.current) if token.last_used_at.nil? || token.last_used_at < 1.minute.ago
    token
  end

  def membership = user.membership_for(organization)

  def allows?(scope) = scopes.include?(scope.to_s)

  def revoke! = update!(revoked_at: Time.current)
  def active? = revoked_at.nil? && (expires_at.nil? || expires_at.future?)

  private

  def scopes_are_known
    errors.add(:scopes, "can't be empty") if scopes.blank?
    unknown = Array(scopes) - SCOPES.keys
    errors.add(:scopes, "include unknown values: #{unknown.join(', ')}") if unknown.any?
  end
end
