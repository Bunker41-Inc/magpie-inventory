module Items
  # Every active item in exactly one group (dashboard "Stock health"):
  # out of stock (nothing on hand), low (at or below the organization-wide
  # minimum or a minimum at a location the member can see, ADR-025), healthy
  # (has a minimum and isn't low), or no minimum set.
  class Health
    GROUPS = {
      "healthy" => "Healthy",
      "low" => "Low",
      "out" => "Out of stock",
      "no_min" => "No minimum set"
    }.freeze

    def initialize(organization, membership:)
      @organization, @membership = organization, membership
    end

    def levels = @levels ||= @organization.reorder_levels.current.visible_to(@membership)

    # The items in a group, within `items` (an item list's other filters).
    def scope(group, items = @organization.items.active)
      case group.to_s
      when "out" then items.out_of_stock
      when "low" then items.in_stock.low_anywhere(levels)
      when "healthy"
        with_minimum = @organization.items.where.not(min_quantity: nil).or(@organization.items.where(id: levels.select(:item_id)))
        items.in_stock.where(id: with_minimum.select(:id)).where.not(id: @organization.items.low_anywhere(levels).select(:id))
      when "no_min" then items.in_stock.where(min_quantity: nil).where.not(id: levels.select(:item_id))
      else raise ArgumentError, "Unknown group"
      end
    end

    def counts = @counts ||= GROUPS.keys.index_with { |group| scope(group).count }
    def total = counts.values.sum

    # Healthy, as a share of all items (the ring on Home, the widgets).
    def healthy_percent = total.zero? ? 0 : (counts["healthy"] * 100.0 / total).round

    # Low or out, as a share of all items.
    def at_risk_percent = total.zero? ? 0 : ((counts["low"] + counts["out"]) * 100.0 / total).round
  end
end
