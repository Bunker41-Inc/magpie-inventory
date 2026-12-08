module Reports
  # Inventory on hand's By location view (ADR-069).
  class LocationSummary < Base
    report title: "Locations", description: "What's in each location, and its value.", filters: %i[location_id]

    def columns
      [ Column.new(key: :location, label: "Location"), Column.new(key: :kind, label: "Type"), Column.new(key: :items, label: "Items (incl. sublocations)", type: :integer),
        Column.new(key: :quantity, label: "Quantity (mixed units)", type: :quantity), Column.new(key: :value, label: "Value", type: :money, cost: true),
        Column.new(key: :last_counted, label: "Last counted", type: :datetime) ]
    end

    def query = organization.locations.active.where(id: location_scope_ids).order(Arel.sql("locations.ancestor_ids || ARRAY[locations.id]"))

    # A parent shows what's on it and every location inside it.
    def row(location)
      levels = StockLevel.where(organization:, location_id: Location.subtree_of(location).select(:id)).where.not(quantity: 0).joins(:item)
      { location: location.path_name, kind: location.kind_label, items: levels.distinct.count(:item_id), quantity: levels.sum(:quantity),
        value: levels.sum("stock_levels.quantity * COALESCE(items.cost, 0)"), last_counted: levels.maximum(:last_counted_at) }
    end
  end
end
