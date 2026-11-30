class StockCountUnknownScan < ApplicationRecord
  include TenantScoped

  belongs_to :stock_count
  belongs_to :location, optional: true
  belongs_to :user
  belongs_to :resolved_item, class_name: "Item", optional: true
  belongs_to :resolved_by, class_name: "User", optional: true

  scope :open, -> { where(status: "open") }

  def open? = status == "open"
end
