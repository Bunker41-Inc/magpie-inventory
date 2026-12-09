module Purchasing
  # What to order: items at or below a location's minimum (ADR-025) or the
  # organization-wide minimum, after counting what's already on order
  # (Purchasing::OnOrder, ADR-074). A location suggestion ships to that location;
  # the organization-wide one counts the location suggestions as incoming, so
  # nothing is ordered twice. Before buying for a location, stock other
  # locations can spare is moved (Inventory::Rebalance, ADR-027), unless moves
  # are turned off. Most urgent first: out of stock, then furthest below the
  # minimum for its size.
  class ReorderSuggestions
    OPEN_STATUSES = OnOrder::OPEN_STATUSES

    # on_order: what's on open orders for it; planned: what the location suggestions in this list will bring (the
    # organization-wide row counts them too, so nothing is ordered twice).
    Suggestion = Data.define(:item, :location, :minimum, :on_hand, :on_order, :moving, :suggested, :vendor, :planned) do
      def initialize(moving: 0, minimum: nil, planned: 0, **) = super
      def key = [ item.id, location&.id ].join("-")
      def out? = on_hand <= 0

      # Out of stock first, then the furthest below the minimum for its size (2 of 10 before 4 of 6), then by name.
      def urgency
        short = minimum.to_d.positive? ? (minimum - on_hand) / minimum : (out? ? 1 : 0)
        [ out? ? 0 : 1, -short, item.name.downcase, location&.path_name.to_s ]
      end

      # How a draft orders it (ADR-026): in whole packs when the item has a pack for ordering, priced per pack.
      def pack = item.order_pack
      def per_package = pack&.quantity || 1
      def order_quantity = pack ? (suggested / per_package).ceil : suggested
      def unit_cost = (item.cost || 0) * per_package
      def cost = item.cost && order_quantity * unit_cost
    end

    # With a membership, location lines are limited to locations it can see,
    # and so are the places stock is moved from.
    def initialize(organization, membership: nil, moves: true)
      @org, @membership, @use_moves = organization, membership, moves
      @on_order = OnOrder.new(organization)
    end

    def call
      @call ||= begin
        @low = [] # [item_id, covered?] for each minimum it's at or below
        location_suggestions = for_locations
        planned = location_suggestions.group_by { |s| s.item.id }.transform_values { |list| list.sum(&:suggested) }
        (location_suggestions + for_organization(planned)).sort_by(&:urgency)
      end
    end

    # Moves to make before buying (Inventory::Rebalance::Move).
    def moves
      call
      @moves
    end

    # How many items at or below a minimum aren't listed because open orders cover them everywhere they're low: what
    # Items::Health counts as On order, from what this has already looked up.
    def covered_count
      call
      @low.group_by(&:first).count { |_, entries| entries.all?(&:last) }
    end

    # Creates one draft PO per vendor and ship-to location for the chosen
    # suggestions (keys from Suggestion#key; item_ids picks organization-wide
    # ones), however many there are. With a stock count, the drafts remember it.
    # Each expects delivery after the vendor's lead time.
    def create_drafts!(actor:, keys: nil, item_ids: [], stock_count: nil)
      raise Authorization::NotAuthorized unless actor.can?("purchasing.manage")
      keys = (keys || item_ids.map { |id| "#{id}-" }).to_set(&:to_s)
      chosen = call.select { |s| s.vendor && keys.include?(s.key) }
      default_location = @org.main_location
      today = @org.zone.today
      pos = chosen.group_by { |s| [ s.vendor, s.location || default_location ] }.map do |(vendor, ship_to), suggestions|
        PurchaseOrder.transaction do
          po = @org.purchase_orders.create!(vendor:, created_by: actor.user, ship_to_location: ship_to, stock_count:, expected_on: vendor.expected_on(today))
          suggestions.sort_by { |s| s.item.name.downcase }.each_with_index do |s, i|
            po.lines.create!(organization: @org, item: s.item, quantity_ordered: s.order_quantity, units_per_package: s.per_package,
                             unit_cost: s.unit_cost, vendor_sku: s.item.vendor_sku, position: i)
          end
          po
        end
      end
      OnOrder.changed!(@org, chosen.map { |s| s.item.id })
      pos
    end

    private

    def for_organization(planned)
      on_order = @on_order.totals
      @org.items.active.low_stock.includes(:vendor, :unit, :item_packs).order(:name).filter_map do |item|
        ordered, coming = on_order[item.id] || 0, planned[item.id] || 0
        @low << [ item.id, item.quantity_on_hand + ordered > item.min_quantity ]
        shortfall = item.min_quantity - (item.quantity_on_hand + ordered + coming)
        next if shortfall.negative?
        suggested = [ item.reorder_quantity || 0, shortfall.ceil(item.decimal_places) ].max
        next unless suggested.positive?
        Suggestion.new(item:, location: nil, minimum: item.min_quantity, on_hand: item.quantity_on_hand, on_order: ordered, planned: coming, suggested:, vendor: item.vendor)
      end
    end

    def for_locations
      @moves = []
      levels = @org.reorder_levels.current.below_minimum.with_on_hand.includes(:location, item: %i[vendor unit item_packs])
      levels = levels.visible_to(@membership) if @membership
      levels = levels.to_a
      return [] if levels.empty?
      # What's on order for each level's location (or a place inside it).
      on_order = @on_order.at_locations(levels.map { |level| [ level.item_id, level.location_id ] })
      incoming = levels.to_h { |level| [ level.id, on_order[[ level.item_id, level.location_id ]] ] }
      levels.each { |level| @low << [ level.item_id, level.on_hand + incoming[level.id] > level.min_quantity ] }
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
