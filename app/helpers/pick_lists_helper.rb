module PickListsHelper
  # "L240871 · exp. Mar 3, 2027 · 18 L available": short, to fit a phone.
  def pick_lot_label(lot, quantity, item)
    [ lot.number, lot.expires_on && "exp. #{lot.expires_on.strftime('%b %-d, %Y')}", quantity && "#{Quantity.format(quantity, item)} available" ].compact.join(" · ")
  end

  # Units of a serialized line's item that can still be picked: in stock where
  # the line picks from, and not already picked on an open list.
  def pick_unit_choices(line)
    held = PickListLineUnit.joins(pick_list_line: :pick_list).where(organization_id: line.organization_id, pick_lists: { status: %w[ready picking] })
    line.item.item_units.in_stock.where(location_id: line.location_id).where.not(id: held.select(:item_unit_id)).order(:serial_number).limit(200)
  end

  # Stock where a line picks from: in its lot, for lot-tracked lines.
  def pick_line_available(line)
    StockLevel.where(organization_id: line.organization_id, item_id: line.item_id, location_id: line.location_id)
              .then { |levels| line.lot_id ? levels.where(lot_id: line.lot_id) : levels }.sum(:quantity)
  end
end
