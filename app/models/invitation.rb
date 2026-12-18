class Invitation < ApplicationRecord
  include TenantScoped

  EXPIRES_IN = 7.days

  belongs_to :role
  belongs_to :invited_by, class_name: "User"
  belongs_to :accepted_by, class_name: "User", optional: true

  attr_reader :token

  normalizes :email, with: ->(email) { email.to_s.strip.downcase }

  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates_same_organization :role
  validate :location_ids_belong_to_organization
  validate :not_already_a_member, on: :create

  before_validation :assign_token, on: :create

  scope :pending, -> { where(accepted_at: nil, revoked_at: nil).where("expires_at > ?", Time.current) }

  # The link from the invitation, or from its reminder (ADR-098).
  def self.find_pending_by_token(token)
    return if token.blank?
    digest = SecureToken.digest(token)
    pending.where(token_digest: digest).or(pending.where(reminder_token_digest: digest)).first
  end

  def pending? = accepted_at.nil? && revoked_at.nil? && expires_at.future?
  def expired? = expires_at.past?

  def revoke! = update!(revoked_at: Time.current)

  # A second link, for the reminder, so the one in the first email still works. Nil if it was reminded already.
  def remind!(now = Time.current)
    token = SecureToken.generate
    reminded = self.class.where(id:, reminded_at: nil).update_all(reminded_at: now, reminder_token_digest: SecureToken.digest(token), updated_at: now)
    token unless reminded.zero?
  end

  # Accepting creates (or reactivates) the membership with the invited role.
  def accept!(user)
    raise ActiveRecord::RecordInvalid.new(self) unless pending?
    transaction do
      lock!
      raise ActiveRecord::RecordInvalid.new(self) unless pending?
      membership = organization.memberships.find_or_initialize_by(user:)
      membership.update!(role:, status: "active", invited_by:)
      location_ids.each do |location_id|
        membership.membership_locations.find_or_create_by!(organization:, location_id:)
      end
      update!(accepted_at: Time.current, accepted_by: user)
      membership
    end
  end

  private

  def assign_token
    @token = SecureToken.generate
    self.token_digest = SecureToken.digest(@token)
    self.expires_at ||= EXPIRES_IN.from_now
  end

  def location_ids_belong_to_organization
    return if location_ids.blank?
    found = organization.locations.where(id: location_ids).count
    errors.add(:location_ids, "are invalid") if found != location_ids.uniq.size
  end

  def not_already_a_member
    return if organization.nil? || email.blank?
    if organization.memberships.active.joins(:user).exists?(users: { email: })
      errors.add(:email, "already belongs to a member of this organization")
    end
  end
end
