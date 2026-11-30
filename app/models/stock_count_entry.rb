# Append-only (database trigger). Never edited; corrections are new entries.
class StockCountEntry < ApplicationRecord
  include TenantScoped

  belongs_to :stock_count
  belongs_to :line, class_name: "StockCountLine", foreign_key: :stock_count_line_id
  belongs_to :user
  belongs_to :item_unit, optional: true

  def readonly? = persisted?
end
