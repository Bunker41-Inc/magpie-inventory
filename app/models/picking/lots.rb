module Picking
  # Which lots a lot-tracked pick list line can come from (ADR-030): lots of
  # the item with stock at the line's location that haven't expired, first to
  # expire first (FEFO), less what other ready or picking lists will take.
  module Lots
    module_function

    # [[lot, quantity available]], first to expire first.
    def available(item:, location:, except_list: nil)
      on_hand = StockLevel.where(organization_id: item.organization_id, item_id: item.id, location_id: location.id)
                          .where.not(lot_id: nil).where("quantity > 0").pluck(:lot_id, :quantity).to_h
      return [] if on_hand.empty?
      held = held(item:, location:, except_list:)
      item.lots.where(id: on_hand.keys).where("expires_on IS NULL OR expires_on >= ?", Date.current).ordered_fefo.filter_map do |lot|
        quantity = on_hand.fetch(lot.id) - held.fetch(lot.id, 0)
        [ lot, quantity ] if quantity.positive?
      end
    end

    def held(item:, location:, except_list:)
      scope = PickListLine.joins(:pick_list).where(organization_id: item.organization_id, item_id: item.id, location_id: location.id)
                          .where.not(lot_id: nil).where(pick_lists: { status: %w[ready picking] })
      scope = scope.where.not(pick_list_id: except_list.id) if except_list
      scope.group(:lot_id).sum(:quantity_requested)
    end
  end
end
