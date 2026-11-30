# Items used together and taken out in one go (ADR-034): a full colour, a
# facial, a brake job, a water-heater install. Using a kit records one
# "Used" removal per line, through the same checks as using one item.
class Kit < ApplicationRecord
  include TenantScoped

  has_many :lines, -> { order(:position, :id) }, class_name: "KitLine", dependent: :delete_all, inverse_of: :kit
  accepts_nested_attributes_for :lines, allow_destroy: true, reject_if: ->(a) { a["item_id"].blank? }

  scope :active, -> { where(archived_at: nil) }
  scope :ordered, -> { order(Arel.sql("lower(name)")) }

  validates :name, presence: true, length: { maximum: 100 }
  validates :notes, length: { maximum: 2000 }
  validate :name_is_unique
  validate { errors.add(:base, "Add at least one item") if lines.reject(&:marked_for_destruction?).empty? }
  validate { errors.add(:base, "Each item can be in a kit once") if lines.reject(&:marked_for_destruction?).map(&:item_id).then { |ids| ids.uniq.size != ids.size } }

  def archived? = archived_at.present?

  private

  def name_is_unique
    taken = organization&.kits&.active&.where("lower(name) = ?", name.to_s.downcase)&.where&.not(id:)&.exists?
    errors.add(:name, "is already used by another kit") if taken
  end
end
