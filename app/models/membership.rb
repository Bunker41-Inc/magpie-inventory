class Membership < ApplicationRecord
  include TenantScoped

  STATUSES = %w[active suspended].freeze

  belongs_to :user
  belongs_to :role
  belongs_to :invited_by, class_name: "User", optional: true
  has_many :membership_locations, dependent: :delete_all
  has_many :restricted_locations, through: :membership_locations, source: :location

  validates :user_id, uniqueness: { scope: :organization_id }
  validates :status, inclusion: { in: STATUSES }
  validates_same_organization :role
  validate :organization_keeps_an_owner, on: :update

  scope :active, -> { where(status: "active") }

  delegate :name, :email, to: :user

  # Set on the stand-in membership Magpie support uses inside an organization (Support, ADR-029).
  attr_accessor :support_session

  def support? = support_session.present?

  def owner? = role.owner?
  # The simple store-staff screens (ADR-033): what's shown, never what's allowed.
  def crew_screens? = role.crew_screens?
  def active? = status == "active"

  # Permission check used by controllers, views and domain operations.
  # `location:` additionally enforces location-restricted memberships.
  def can?(permission, location: nil)
    return false unless active?
    return false unless role.grants?(permission)
    location.nil? || location_permitted?(location)
  end

  def restricted_to_locations? = allowed_location_ids.any?

  def allowed_location_ids
    @allowed_location_ids ||= membership_locations.loaded? ? membership_locations.map(&:location_id) : membership_locations.pluck(:location_id)
  end

  def location_permitted?(location)
    return false unless location.organization_id == organization_id
    return true unless restricted_to_locations?
    allowed_location_ids.include?(location.id) || location.ancestor_ids.intersect?(allowed_location_ids)
  end

  # Locations this membership may see (all, or the permitted subtrees).
  def visible_locations
    scope = organization.locations
    return scope unless restricted_to_locations?
    scope.where("locations.id IN (:ids) OR locations.ancestor_ids && ARRAY[:ids]::bigint[]", ids: allowed_location_ids)
  end

  def reset_permission_cache! = @allowed_location_ids = nil

  def notification_channel?(kind, channel)
    prefs = notification_preferences.fetch(kind.to_s, nil)
    return Notifications::DEFAULT_CHANNELS.fetch(kind.to_s, %w[in_app]).include?(channel.to_s) if prefs.nil?
    Array(prefs).include?(channel.to_s)
  end

  private

  def organization_keeps_an_owner
    return unless (role_id_changed? || status_changed?) && role_id_was
    previous_role = organization.roles.find_by(id: role_id_was)
    return unless previous_role&.owner?
    remaining = organization.memberships.active.joins(:role).where(roles: { key: "owner" }).where.not(id: id).count
    errors.add(:base, "An organization needs at least one owner") if remaining.zero? && !(owner? && active?)
  end
end
