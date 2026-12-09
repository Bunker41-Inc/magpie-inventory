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

  # Why a row is on What to reorder, in one line (ADR-074): "min 9 · have 4 · 12 on order", plus what other rows in
  # the list bring for its places and what's being moved in first.
  def reorder_reason(suggestion)
    item = suggestion.item
    parts = [ "min #{qty(suggestion.minimum, item, unit: false)}", "have #{qty(suggestion.on_hand, item, unit: false)}" ]
    parts << "#{qty(suggestion.on_order, item, unit: false)} on order" if suggestion.on_order.positive?
    parts << "#{qty(suggestion.planned, item, unit: false)} in this list for single places" if suggestion.planned.positive?
    parts << "#{qty(suggestion.moving, item, unit: false)} moving in" if suggestion.moving.positive?
    # No Usually reorder: a few weeks' use instead of just enough to sit at the minimum (ADR-078).
    parts << "#{Inventory::Forecast::REORDER_DAYS / 7} weeks' use at #{usage_rate_words(suggestion.daily_rate, item)}" if suggestion.by_usage
    parts.join(" · ")
  end

  # "12 ea on order · PO-000040 · due Dec 14" for each open order with some of the item still to come
  # (Purchasing::OnOrder entries, ADR-074). link: false inside something that's already a link.
  def on_order_lines(item, entries, link: true)
    Array(entries).map do |entry|
      po = entry.purchase_order
      reference = link ? link_to(po.reference, purchase_order_path(po), class: "link") : po.reference
      safe_join([ "#{qty(entry.quantity, item)} on order", reference, po.progress(current_organization.zone.today) ].compact, " · ")
    end
  end
end
