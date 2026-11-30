# An owner's consent for Magpie support to open the organization (ADR-029):
# view only, or view and make changes, until it expires or is revoked. One
# open grant at a time; granting again replaces it.
class SupportGrant < ApplicationRecord
  include TenantScoped

  ACCESS = { "view" => "View only", "full" => "View and make changes" }.freeze
  DURATIONS = { "1" => 1.day, "3" => 3.days, "7" => 7.days }.freeze

  belongs_to :granted_by, class_name: "User"
  belongs_to :revoked_by, class_name: "User", optional: true
  has_many :sessions, class_name: "SupportSession", dependent: :restrict_with_error

  validates :access, inclusion: { in: ACCESS.keys }
  validates :note, length: { maximum: 1000 }
  validate { errors.add(:expires_at, "can be at most 7 days away") if expires_at && expires_at > 7.days.from_now + 1.minute }

  scope :active, -> { where(revoked_at: nil).where("support_grants.expires_at > ?", Time.current) }

  def self.current_for(organization) = organization.support_grants.active.order(created_at: :desc).first

  # Replaces any open grant (an owner changing the length or access).
  def self.grant!(organization:, by:, access:, days:, note: nil)
    duration = DURATIONS.fetch(days.to_s) { raise ArgumentError, "Choose how long" }
    transaction do
      active.where(organization:).find_each { |grant| grant.revoke!(by:, audit: false) }
      create!(organization:, granted_by: by, access:, note: note.presence, expires_at: duration.from_now)
    end
  end

  def active? = revoked_at.nil? && expires_at.future?
  def access_label = ACCESS[access]
  def full? = access == "full"

  # Ends access now, including any session that's open.
  def revoke!(by:, audit: true)
    transaction do
      update!(revoked_at: Time.current, revoked_by: by)
      sessions.open.find_each(&:end!)
    end
    AuditEvent.record("support.access_revoked", organization:, user: by, auditable: self) if audit
  end
end
