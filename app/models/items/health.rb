module Items
  # Every active item in exactly one group (Home's "Stock health", ADR-074). Low means at or below a minimum: the
  # organization-wide one on the item, or one at a location the member can see (ADR-025). Of the items with a
  # minimum, those low somewhere are low, out of stock (nothing on hand), or on order (open purchase orders cover
  # every shortfall, Purchasing::OnOrder, so nothing needs doing); the rest are healthy. Items without a minimum
  # aren't at risk: out, not stocked when there's none on hand, otherwise no minimum set.
  class Health
    GROUPS = {
      "healthy" => "Healthy",
      "low" => "Low",
      "out" => "Out of stock",
      "on_order" => "On order",
      "not_stocked" => "Out, not stocked",
      "no_min" => "No minimum set"
    }.freeze
    # What needs ordering: low or out, and not on order.
    AT_RISK = %w[low out].freeze

    def initialize(organization, membership:)
      @organization, @membership = organization, membership
      @on_order = Purchasing::OnOrder.new(organization)
    end

    def levels = @levels ||= @organization.reorder_levels.current.visible_to(@membership)

    # The items in a group, within `items` (an item list's other filters). "at_risk" is low and out together.
    def scope(group, items = @organization.items.active)
      case group.to_s
      when "low" then items.in_stock.where(id: short_ids)
      when "out" then items.out_of_stock.where(id: with_minimum.select(:id)).where.not(id: covered_ids)
      when "at_risk" then items.where(id: short_ids).or(items.out_of_stock.where(id: with_minimum.select(:id)).where.not(id: covered_ids))
      when "on_order" then items.where(id: covered_ids)
      when "healthy" then items.in_stock.where(id: with_minimum.select(:id)).where.not(id: low_ids)
      when "not_stocked" then items.out_of_stock.where.not(id: with_minimum.select(:id))
      when "no_min" then items.in_stock.where.not(id: with_minimum.select(:id))
      else raise ArgumentError, "Unknown group"
      end
    end

    # Counted, not listed: how many items with and without a minimum have stock or none, then the few low ones sorted
    # into low, out and on order.
    def counts
      @counts ||= begin
        cells = @organization.items.active.group(Arel.sql("items.quantity_on_hand <= 0"), Arel.sql(with_minimum_sql)).count
        out_with, out_without, in_with, in_without = [ [ true, true ], [ true, false ], [ false, true ], [ false, false ] ].map { |key| cells[key] || 0 }
        out = @organization.items.active.out_of_stock.where(id: low_ids).pluck(:id)
        { "healthy" => in_with - (low_ids - out).size, "low" => (short_ids - out).size, "out" => out_with - (covered_ids & out).size,
          "on_order" => covered_ids.size, "not_stocked" => out_without, "no_min" => in_without }
      end
    end

    def total = counts.values.sum

    # Low or out, and not on order: what Needs you counts and What to reorder lists.
    def at_risk = counts.values_at(*AT_RISK).sum
    # At or below a minimum, on order or not (the Low and out of stock report).
    def low_or_out = at_risk + counts["on_order"]
    def with_minimum_count = low_or_out + counts["healthy"]
    def without_minimum_count = counts["not_stocked"] + counts["no_min"]
    # Whether any item has a minimum yet: without one, nothing can be low.
    def minimums? = with_minimum_count.positive?

    # Healthy, as a share of all items (the ring on Home, the widgets).
    def healthy_percent = total.zero? ? 0 : (counts["healthy"] * 100.0 / total).round

    # Low or out and not on order, as a share of all items.
    def at_risk_percent = total.zero? ? 0 : (at_risk * 100.0 / total).round

    # { item_id => group } for a page of items, for their badges.
    def groups_for(item_ids)
      return {} if item_ids.blank?
      @organization.items.where(id: item_ids).pluck(:id, Arel.sql(group_sql(item_ids))).to_h
    end

    def group_of(item) = groups_for([ item.id ])[item.id]

    private

    # A minimum for all locations, or one at a location the member can see.
    def with_minimum
      @organization.items.where.not(min_quantity: nil).or(@organization.items.where(id: levels.select(:item_id)))
    end

    def low_ids(within = nil) = assess(within)[:low]
    def short_ids(within = nil) = assess(within)[:short]
    def covered_ids(within = nil) = assess(within)[:low] - assess(within)[:short]

    # Which items (of these, for a page of them) are low somewhere, and which of those are short: on hand plus what's
    # on order still at or below the minimum. For a location's minimum, only orders delivering there (or inside it)
    # count, as What to reorder counts them. Low items are few, so this is worked out here rather than in SQL.
    def assess(within)
      (@assessed ||= {})[within] ||= begin
        items = within ? @organization.items.active.where(id: within) : @organization.items.active
        everywhere = items.low_stock.pluck(:id, :quantity_on_hand, :min_quantity)
        places = (within ? levels.where(item_id: within) : levels).below_minimum
                 .pluck(:item_id, :location_id, :min_quantity, Arel.sql("(#{ReorderLevel::ON_HAND_SQL})"))
        low = (everywhere.map(&:first) + places.map(&:first)).uniq
        if @on_order.enabled? && low.any?
          totals = @on_order.totals(low)
          at = @on_order.at_locations(places.map { |item_id, location_id, *| [ item_id, location_id ] })
          short = everywhere.filter_map { |id, on_hand, min| id if on_hand + (totals[id] || 0) <= min } +
                  places.filter_map { |id, location_id, min, on_hand| id if on_hand.to_d + at[[ id, location_id ]] <= min }
          { low:, short: short.uniq }
        else
          { low:, short: low }
        end
      end
    end

    def with_minimum_sql = "items.min_quantity IS NOT NULL OR items.id IN (#{levels.select(:item_id).to_sql})"

    # Each item's group, as SQL: on order first (it may be out of stock too), then out, low, healthy.
    def group_sql(within = nil)
      any = ->(ids) { ActiveRecord::Base.sanitize_sql_array([ "items.id = ANY(ARRAY[?]::bigint[])", ids.presence || [ nil ] ]) }
      with_min = "(#{with_minimum_sql})"
      <<~SQL.squish
        CASE WHEN #{any.(covered_ids(within))} THEN 'on_order'
             WHEN #{with_min} AND items.quantity_on_hand <= 0 THEN 'out'
             WHEN #{any.(short_ids(within))} THEN 'low'
             WHEN #{with_min} THEN 'healthy'
             WHEN items.quantity_on_hand <= 0 THEN 'not_stocked'
             ELSE 'no_min' END
      SQL
    end
  end
end
