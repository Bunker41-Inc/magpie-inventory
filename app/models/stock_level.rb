# Projection of the current balance per (item, location, lot). Written only by
# Inventory::Ledger via SQL under row locks; reconstructable from movements.
class StockLevel < ApplicationRecord
  include TenantScoped

  belongs_to :item
  belongs_to :location
  belongs_to :lot, optional: true

  scope :nonzero, -> { where.not(quantity: 0) }

  def readonly? = persisted?
end
