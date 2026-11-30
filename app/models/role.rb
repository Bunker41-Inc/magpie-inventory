class Role < ApplicationRecord
  include TenantScoped

  has_many :memberships, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 50 }, uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :key, presence: true, uniqueness: { scope: :organization_id }
  validate :permissions_are_known
  validate :system_roles_are_immutable, on: :update
  validate :owners_keep_the_full_app
  validate { errors.add(:crew_jobs, "include unknown buttons") if (crew_jobs - Crew::Jobs::KEYS - %w[none]).any? }

  before_validation :assign_key, on: :create
  before_validation { self.permissions = Array(permissions).map(&:to_s).compact_blank.uniq.sort }

  scope :ordered, -> { order(Arel.sql("CASE key WHEN 'owner' THEN 0 WHEN 'admin' THEN 1 WHEN 'manager' THEN 2 WHEN 'member' THEN 3 WHEN 'crew' THEN 4 WHEN 'viewer' THEN 5 ELSE 6 END"), :name) }

  def owner? = key == "owner"
  def custom? = !system?

  def grants?(permission) = permissions.include?(permission.to_s)

  # Can a membership holding `granter` hand this role to someone else? Prevents
  # privilege escalation: nobody can grant permissions they don't hold, and only
  # owners can create other owners.
  def grantable_by?(granter)
    return granter.owner? if owner?
    (permissions - granter.role.permissions).empty?
  end

  private

  def assign_key
    self.key ||= "custom-#{SecureRandom.hex(4)}"
  end

  def permissions_are_known
    unknown = permissions - Permissions::KEYS
    errors.add(:permissions, "include unknown values: #{unknown.join(', ')}") if unknown.any?
  end

  def owners_keep_the_full_app
    errors.add(:crew_screens, "can't be used for owners") if owner? && crew_screens?
  end

  def system_roles_are_immutable
    errors.add(:base, "Built-in roles can't be changed") if system? && (permissions_changed? || key_changed?)
  end
end
