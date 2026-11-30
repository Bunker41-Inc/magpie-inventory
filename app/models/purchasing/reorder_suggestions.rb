module Purchasing
  # What to order: items at or below a location's minimum (ADR-025) or the
  # organization-wide minimum, after counting what's already on order. A
  # location suggestion ships to that location; the organization-wide one
  # counts the location suggestions as incoming, so nothing is ordered twice.
  # Before buying for a location, stock other locations can spare is moved
  # (Inventory::Rebalance, ADR-027), unless moves are turned off.
  class ReorderSuggestions
    OPEN_STATUSES = %w[draft pending_approval approved ordered partially_received].freeze

    Suggestion = Data.define(:item, :location, :minimum, :on_hand, :on_order, :moving, :suggested, :vendor) do
      def initialize(moving: 0, minimum: nil, **) = super
      def key = [ item.id, location&.id ].join("-")
    end

    # With a membership, location lines are limited to locations it can see,
    # and so are the places stock is moved from.
    def initialize(organization, membership: nil, moves: true)
      @org, @membership, @use_moves = organization, membership, moves
    end

    def call
      @call ||= begin
        location_suggestions = for_locations
        planned = location_suggestions.group_by { |s| s.item.id }.transform_values { |list| list.sum(&:suggested) }
        location_suggestions + for_organization(planned)
      end
    end

    # Moves to make before buying (Inventory::Rebalance::Move).
    def moves
      call
      @moves
    end

    # Creates one draft PO per vendor and ship-to location for the chosen
    # suggestions (keys from Suggestion#key; item_ids picks organization-wide
    # ones). With a stock count, the drafts remember it.
    def create_drafts!(actor:, keys: nil, item_ids: [], stock_count: nil)
      raise Authorization::NotAuthorized unless actor.can?("purchasing.manage")
      keys ||= item_ids.map { |id| "#{id}-" }
      chosen = call.select { |s| keys.map(&:to_s).include?(s.key) && s.vendor }
      default_location = @org.main_location
      chosen.group_by { |s| [ s.vendor, s.location || default_location ] }.map do |(vendor, ship_to), suggestions|
        po = @org.purchase_orders.create!(vendor:, created_by: actor.user, ship_to_location: ship_to, stock_count:)
        suggestions.each_with_index do |s, i|
          # In the item's ordering pack when it has one (ADR-026): whole packs, priced per pack.
          pack = s.item.order_pack
          per = pack&.quantity || 1
          po.lines.create!(organization: @org, item: s.item, quantity_ordered: pack ? (s.suggested / per).ceil : s.suggested, units_per_package: per,
                           unit_cost: (s.item.cost || 0) * per, vendor_sku: s.item.vendor_sku, position: i)
        end
        po
      end
    end

    private

    def open_lines
      PurchaseOrderLine.joins(:purchase_order).where(organization: @org, purchase_orders: { status: OPEN_STATUSES })
    end

    def outstanding = "GREATEST(quantity_ordered - quantity_received, 0) * units_per_package"

    def for_organization(planned)
      on_order = open_lines.group(:item_id).sum(outstanding)
      @org.items.active.low_stock.includes(:vendor, :unit, :item_packs).order(:name).filter_map do |item|
        incoming = (on_order[item.id] || 0) + (planned[item.id] || 0)
        shortfall = item.min_quantity - (item.quantity_on_hand + incoming)
        next if shortfall.negative?
        suggested = [ item.reorder_quantity || 0, shortfall.ceil(item.decimal_places) ].max
        next unless suggested.positive?
        Suggestion.new(item:, location: nil, minimum: item.min_quantity, on_hand: item.quantity_on_hand, on_order: incoming, suggested:, vendor: item.vendor)
      end
    end

    def for_locations
      @moves = []
      levels = @org.reorder_levels.current.below_minimum.with_on_hand.includes(:location, item: %i[vendor unit item_packs])
      levels = levels.visible_to(@membership) if @membership
      levels = levels.to_a
      return [] if levels.empty?
      # Outstanding quantities by item and ship-to location; a line counts for
      # a level when it ships to the level's location or somewhere inside it.
      on_order = open_lines.where(item_id: levels.map(&:item_id)).where.not(purchase_orders: { ship_to_location_id: nil })
                           .group(:item_id, "purchase_orders.ship_to_location_id").sum(outstanding)
      ancestors = @org.locations.where(id: on_order.keys.map(&:last)).pluck(:id, :ancestor_ids).to_h
      incoming = levels.to_h do |level|
        [ level.id, on_order.sum { |(item_id, ship_to), qty| item_id == level.item_id && (ship_to == level.location_id || ancestors[ship_to].to_a.include?(level.location_id)) ? qty : 0 } ]
      end
      rebalance = Inventory::Rebalance.new(@org, membership: @membership)
      @moves = rebalance.plan(levels.map { |level| [ level, incoming[level.id] ] }) if @use_moves
      levels.sort_by { |l| [ l.item.name, l.location.path_name ] }.filter_map do |level|
        moving = rebalance.moving_into(level)
        suggested = level.suggested_quantity(incoming: incoming[level.id] + moving)
        next unless suggested.positive?
        Suggestion.new(item: level.item, location: level.location, minimum: level.min_quantity, on_hand: level.on_hand, on_order: incoming[level.id], moving:,
                       suggested:, vendor: level.item.vendor)
      end
    end
  end
end
