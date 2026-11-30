# One item and how much of it a kit uses (ADR-034).
class KitLine < ApplicationRecord
  include TenantScoped

  belongs_to :kit, inverse_of: :lines
  belongs_to :item

  before_validation { self.organization ||= kit&.organization }

  validates :quantity, numericality: { greater_than: 0 }
  validates_same_organization :kit, :item
  validate { errors.add(:base, "#{item.name} has serial numbers, so it can't be in a kit") if item&.serialized? }
end
