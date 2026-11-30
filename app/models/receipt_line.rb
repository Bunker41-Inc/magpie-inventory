class ReceiptLine < ApplicationRecord
  include TenantScoped

  belongs_to :receipt
  belongs_to :purchase_order_line
  belongs_to :lot, optional: true

  # Serial units that arrived on this line (ADR-030).
  def units = ItemUnit.where(organization_id:, id: item_unit_ids).order(:serial_number)
end
