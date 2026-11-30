class PurchaseOrderLine < ApplicationRecord
  include TenantScoped

  belongs_to :purchase_order
  belongs_to :item
  has_many :receipt_lines, dependent: :restrict_with_error

  validates :quantity_ordered, numericality: { greater_than: 0 }
  validates :unit_cost, numericality: { greater_than_or_equal_to: 0 }
  validates :units_per_package, numericality: { greater_than: 0 }
  validates_same_organization :item, :purchase_order

  before_validation { self.organization ||= purchase_order&.organization }
  # A blank cost means none recorded (many teams don't track costs).
  before_validation { self.unit_cost ||= 0 }

  def outstanding = [ quantity_ordered - quantity_received, 0 ].max
  def line_total = quantity_ordered.to_d * unit_cost.to_d
  def stock_quantity(packages) = packages * units_per_package
  def unit_cost_per_stock_unit = units_per_package.zero? ? unit_cost : unit_cost / units_per_package
end
