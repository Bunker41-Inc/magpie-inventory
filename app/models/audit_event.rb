# Append-only audit trail for non-ledger changes (item edits, settings,
# membership changes, exports, sign-ins). Stock changes are audited by the
# ledger itself (stock_transactions + stock_movements).
class AuditEvent < ApplicationRecord
  REDACTED_KEYS = %w[password encrypted_password token token_digest otp_secret secret api_key credentials].freeze

  belongs_to :organization, optional: true
  belongs_to :user, optional: true
  belongs_to :auditable, polymorphic: true, optional: true

  validates :action, presence: true

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def readonly? = persisted?

  # Events outlive the kinds of record they name (jobs went in ADR-064, sales imports in ADR-068): one about a model
  # the app no longer has reads as about a deleted record, instead of failing to load.
  def self.polymorphic_class_for(name)
    super
  rescue NameError
    nil
  end

  def self.record(action, organization: Current.organization, user: Current.user, auditable: nil, data: {})
    session = Current.membership&.support_session
    data = data.merge(support_session_id: session.id) if session && session.organization_id == organization&.id
    create!(
      action:, organization:, user:, auditable:, data: redact(data.as_json),
      request_id: Current.request_id, ip_address: Current.ip_address, user_agent: Current.user_agent.to_s.first(500)
    )
  end

  # Records attribute changes for a model, excluding noise and secrets.
  def self.record_changes(action, record, changes = record.saved_changes, **)
    filtered = changes.except("updated_at", "created_at", "search_vector", "search_text", "quantity_on_hand")
    return if filtered.empty? && action.end_with?(".updated")
    record(action, auditable: record, data: { changes: filtered }, **)
  end

  def self.redact(value)
    case value
    when Hash then value.to_h { |k, v| [ k, REDACTED_KEYS.any? { |r| k.to_s.include?(r) } ? "[REDACTED]" : redact(v) ] }
    when Array then value.map { |v| redact(v) }
    else value
    end
  end
end
