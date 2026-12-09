# A link to share for a role (ADR-077), for a team that's easier to reach in a group chat than address by address.
# Anyone who opens it can join with that role (and only those places), so it expires, takes a set number of people,
# can be turned off, and never makes an owner. Joining counts against the plan's seats like any member. Only people
# who can invite see it: the token is kept as a digest to find the link by, and encrypted so they can copy it again.
class InviteLink < ApplicationRecord
  include TenantScoped

  EXPIRY_CHOICES = { "1 day" => 1, "7 days" => 7, "30 days" => 30 }.freeze # days
  USES_CHOICES = [ 1, 5, 10, 25, 50 ].freeze
  DEFAULT_DAYS = 7
  DEFAULT_USES = 10

  # Why a link can't be used, in words for the person who opened it.
  class Unavailable < StandardError; end

  belongs_to :role
  belongs_to :created_by, class_name: "User"

  encrypts :token

  validates :max_uses, numericality: { only_integer: true, in: 1..100 }
  validates_same_organization :role
  validate :location_ids_belong_to_organization
  validate(on: :create) { errors.add(:role, "can't be Owner: invite owners by email") if role&.owner? }

  before_validation :assign_token, on: :create

  scope :active, -> { where(revoked_at: nil).where("expires_at > ?", Time.current).where("uses_count < max_uses") }

  def self.for_token(token)
    find_by(token_digest: SecureToken.digest(token)) if token.present?
  end

  def active? = revoked_at.nil? && expires_at.future? && uses_count < max_uses
  def uses_left = [ max_uses - uses_count, 0 ].max
  def revoke! = update!(revoked_at: Time.current)
  def locations = organization.locations.where(id: location_ids)

  # Why it can't be used, or nil.
  def unavailable_reason
    if revoked_at then "This link was turned off."
    elsif expires_at.past? then "This link has expired."
    elsif uses_count >= max_uses then "This link has been used as many times as it allows."
    end
  end

  # Joins the organization with the link's role and places, using up one of its uses. A suspended member stays
  # suspended, and someone removed comes back only by an emailed invitation: a link isn't a way back in, since one
  # shared in a group chat may still reach them.
  def join!(user)
    transaction do
      lock!
      reason = unavailable_reason
      raise Unavailable, "#{reason} Ask whoever shared it for a new one." if reason
      membership = organization.memberships.find_by(user:)
      raise Unavailable, "You're already in #{organization.name}." if membership&.active?
      raise Unavailable, "Your access to #{organization.name} is paused. Ask someone who manages it." if membership
      raise Unavailable, "You were removed from #{organization.name}, so a link can't add you back. Ask someone who manages it to invite you by email." if removed?(user)
      raise Unavailable, "#{organization.name} has no room for more people on its plan. Let whoever shared the link know." unless organization.within_limit?(:members)
      membership = organization.memberships.create!(user:, role:, status: "active", invited_by: created_by)
      locations.each { |location| membership.membership_locations.create!(organization:, location:) }
      increment!(:uses_count)
      membership
    end
  end

  private

  def removed?(user) = AuditEvent.where(organization_id:, action: "membership.removed").where("data->>'user_id' = ?", user.id.to_s).exists?

  def assign_token
    self.token = SecureToken.generate(24)
    self.token_digest = SecureToken.digest(token)
    self.expires_at ||= DEFAULT_DAYS.days.from_now
    self.max_uses ||= DEFAULT_USES
  end

  def location_ids_belong_to_organization
    return if location_ids.blank?
    errors.add(:location_ids, "are invalid") if organization.locations.where(id: location_ids).count != location_ids.uniq.size
  end
end
