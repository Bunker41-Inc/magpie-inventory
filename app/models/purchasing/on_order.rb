module Purchasing
  # What's on order and not here yet (ADR-074): each open purchase order line's outstanding quantity, in stock units.
  # Open is draft to partly received, so a draft counts and nothing is ordered twice. What to reorder
  # (ReorderSuggestions), stock health (Items::Health), the item pages and lists, the low stock report and the stock
  # alerts all read it from here. Only when purchase orders are on: with them off, nothing is on order.
  class OnOrder
    OPEN_STATUSES = %w[draft pending_approval approved ordered partially_received].freeze
    # Sent to the vendor, so it's on its way rather than still being ordered.
    PLACED_STATUSES = %w[ordered partially_received].freeze
    # A line's outstanding quantity in stock units.
    OUTSTANDING = "GREATEST(purchase_order_lines.quantity_ordered - purchase_order_lines.quantity_received, 0) * purchase_order_lines.units_per_package".freeze

    # One open order's outstanding quantity of one item.
    Entry = Data.define(:purchase_order, :quantity) do
      delegate :reference, :expected_on, :status, to: :purchase_order
      def placed? = PLACED_STATUSES.include?(purchase_order.status)
      # Delivering to the location or somewhere inside it, so it counts for that location's minimum.
      def for?(location)
        ship_to = purchase_order.ship_to_location
        ship_to.present? && (ship_to.id == location.id || ship_to.ancestor_ids.include?(location.id))
      end
    end

    def self.enabled?(organization) = organization.feature?("purchasing")

    def initialize(organization)
      @org = organization
    end

    def enabled?
      @enabled = self.class.enabled?(@org) unless defined?(@enabled)
      @enabled
    end

    # Open lines, joined to their orders.
    def lines
      return PurchaseOrderLine.none unless enabled?
      PurchaseOrderLine.joins(:purchase_order).where(organization: @org, purchase_orders: { status: OPEN_STATUSES })
    end

    # { item_id => outstanding }.
    def totals(item_ids = nil)
      scope = item_ids ? lines.where(item_id: item_ids) : lines
      scope.group(:item_id).sum(OUTSTANDING)
    end

    # { [item_id, ship_to_location_id] => outstanding }, for location minimums.
    def by_ship_to(item_ids)
      lines.where(item_id: item_ids).where.not(purchase_orders: { ship_to_location_id: nil })
           .group(:item_id, "purchase_orders.ship_to_location_id").sum(OUTSTANDING)
    end

    # { item_id => [Entry] }: each open order with some of the item still to come, the soonest expected first.
    def entries(item_ids)
      return {} if item_ids.blank? || !enabled?
      rows = lines.where(item_id: item_ids).where("purchase_order_lines.quantity_ordered > purchase_order_lines.quantity_received")
                  .group(:item_id, :purchase_order_id).sum(OUTSTANDING)
      orders = @org.purchase_orders.includes(:ship_to_location).where(id: rows.keys.map(&:last).uniq).index_by(&:id)
      rows.group_by { |(item_id, _), _| item_id }.transform_values do |pairs|
        pairs.map { |(_, po_id), quantity| Entry.new(purchase_order: orders.fetch(po_id), quantity:) }
             .sort_by { |e| [ e.expected_on || Date.new(9999), e.purchase_order.number ] }
      end
    end

    # { [item_id, location_id] => outstanding } for location minimums: orders delivering to the location or to a place
    # inside it count for it.
    def at_locations(pairs)
      pairs = pairs.uniq
      return pairs.index_with(0) if pairs.empty? || !enabled?
      shipping = by_ship_to(pairs.map(&:first).uniq)
      ancestors = @org.locations.where(id: shipping.keys.map(&:last).uniq).pluck(:id, :ancestor_ids).to_h
      pairs.index_with do |item_id, location_id|
        shipping.sum { |(id, ship_to), qty| id == item_id && (ship_to == location_id || ancestors[ship_to].to_a.include?(location_id)) ? qty : 0 }
      end
    end

    # A change to what's on order of these items: their low and out-of-stock alerts are looked at again, as after a
    # stock change (an order covering the shortfall resolves them; a cancelled one brings them back).
    def self.changed!(organization, item_ids)
      ids = Array(item_ids).compact.uniq
      StockAlertsJob.perform_later(organization.id, ids) if ids.any?
    end
  end
end
