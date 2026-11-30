module Inventory
  # Move before you buy (ADR-027). For locations below their minimum, finds
  # stock elsewhere that can be spared and plans moves for it, so the reorder
  # list only buys what moving can't cover.
  #
  # Stock can be spared when moving it keeps every minimum around the place it
  # comes from above that minimum (a minimum that also covers the destination
  # doesn't change), and it isn't reserved. Stock with no minimum around it can
  # all be moved. The biggest piles go first. Deeper locations are planned
  # first, so a move into a room also counts for the building around it.
  #
  # Nothing is stored: once the moves are made the locations are no longer low,
  # and the plan comes out empty.
  class Rebalance
    Move = Data.define(:item, :from, :to, :lot, :quantity) do
      def key = [ item.id, from.id, to.id, lot&.id ].join("-")
      def serialized? = item.serialized?
    end

    Source = Struct.new(:item_id, :location, :lot, :quantity)

    attr_reader :moves

    # With a membership, stock is only taken from locations it can see.
    def initialize(organization, membership: nil)
      @org, @membership = organization, membership
      @moves, @on_hand = [], {}
    end

    # needs: [[reorder_level, incoming], ...] for levels below their minimum,
    # with what's already on order for each. Returns the moves.
    def plan(needs)
      return @moves if needs.empty?
      item_ids = needs.map { |level, _| level.item_id }.uniq
      levels = @org.reorder_levels.current.with_on_hand.where(item_id: item_ids).includes(:location).to_a.group_by(&:item_id)
      levels.each_value { |list| list.each { |level| @on_hand[level.id] = level.on_hand } }
      sources = sources_for(item_ids)

      needs.sort_by { |level, _| [ level.item.name.downcase, -level.location.depth, level.location.path_name ] }.each do |need, incoming|
        wanted = need.suggested_quantity(incoming:, on_hand: on_hand_after(need))
        next unless wanted.positive?
        cover(need, wanted, levels[need.item_id].to_a, sources[need.item_id].to_a)
      end
      @moves
    end

    # A level's stock once the planned moves are made.
    def on_hand_after(level) = @on_hand.fetch(level.id) { level.on_hand }

    # How much the planned moves bring into a level.
    def moving_into(level) = on_hand_after(level) - level.on_hand

    private

    def cover(need, wanted, item_levels, item_sources)
      to = need.location
      places = item_sources.reject { |s| s.location.id == to.id || s.location.descendant_of?(to) }
      places.sort_by { |s| [ -spare(s, to, item_levels, need.item), s.location.path_name ] }.each do |source|
        break unless wanted.positive?
        quantity = [ wanted, spare(source, to, item_levels, need.item) ].min
        next unless quantity.positive?
        @moves << Move.new(item: need.item, from: source.location, to:, lot: source.lot, quantity:)
        source.quantity -= quantity
        wanted -= quantity
        item_levels.each do |level|
          from_inside, to_inside = covers?(level, source.location), covers?(level, to)
          @on_hand[level.id] -= quantity if from_inside && !to_inside
          @on_hand[level.id] += quantity if to_inside && !from_inside
        end
      end
    end

    # What can leave a source for `to`: its stock, less what each minimum
    # around it (that doesn't also cover `to`) needs to stay above.
    def spare(source, to, item_levels, item)
      step = BigDecimal(1) / (10**item.decimal_places)
      limits = item_levels.select { |level| covers?(level, source.location) && !covers?(level, to) }
                          .map { |level| on_hand_after(level) - level.min_quantity - step }
      [ source.quantity, *limits ].min.floor(item.decimal_places)
    end

    def covers?(level, location) = level.location_id == location.id || location.ancestor_ids.include?(level.location_id)

    # Stock on hand by item, place and lot, less active reservations at that place.
    def sources_for(item_ids)
      levels = StockLevel.where(organization_id: @org.id, item_id: item_ids).where("stock_levels.quantity > 0")
                         .joins(:location).merge(Location.active).includes(:location, :lot)
      levels = levels.where(location_id: @membership.visible_locations.select(:id)) if @membership
      reserved = Reservation.active.where(organization_id: @org.id, item_id: item_ids).group(:item_id, :location_id).sum(:quantity)
      levels.to_a.sort_by { |l| [ l.lot&.expires_on || Date.new(9999), l.id ] }.filter_map do |level|
        key = [ level.item_id, level.location_id ]
        held = [ reserved[key].to_d, level.quantity ].min
        reserved[key] = reserved[key].to_d - held
        quantity = level.quantity - held
        Source.new(level.item_id, level.location, level.lot, quantity) if quantity.positive?
      end.group_by(&:item_id)
    end
  end
end
