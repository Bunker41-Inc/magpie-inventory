# One use of a support grant by a Magpie staff member (ADR-029), with the
# reason they gave. Open until they end it, or the grant expires or is revoked.
class SupportSession < ApplicationRecord
  include TenantScoped

  belongs_to :grant, class_name: "SupportGrant", foreign_key: :support_grant_id, inverse_of: :sessions
  belongs_to :user

  validates :reason, presence: true, length: { maximum: 500 }
  validates_same_organization :grant
  validate { errors.add(:user, "isn't Magpie staff") unless user&.staff? }

  scope :open, -> { where(ended_at: nil) }

  def active? = ended_at.nil? && grant.active?

  def end!
    update!(ended_at: Time.current) if ended_at.nil?
  end
end
