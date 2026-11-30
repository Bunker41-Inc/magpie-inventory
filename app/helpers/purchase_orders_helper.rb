module PurchaseOrdersHelper
  # "4 × Gloves" plus the lot or serial numbers that arrived (ADR-030).
  def receipt_line_summary(receipt_line)
    item = receipt_line.purchase_order_line.item
    summary = "#{Quantity.to_api(receipt_line.quantity)} × #{item.name}"
    if receipt_line.lot
      summary += " (lot #{receipt_line.lot.number}#{", exp. #{receipt_line.lot.expires_on.to_fs(:long)}" if receipt_line.lot.expires_on})"
    elsif receipt_line.item_unit_ids.any?
      summary += " (#{receipt_line.units.pluck(:serial_number).to_sentence})"
    end
    summary
  end
end
