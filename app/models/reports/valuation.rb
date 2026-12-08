module Reports
  class Valuation < Base
    # By top-level category: the item's own, or the one it's inside.
    TOP_CATEGORY = "LEFT JOIN categories item_categories ON item_categories.id = items.category_id " \
                   "LEFT JOIN categories ON categories.id = COALESCE(item_categories.ancestor_ids[1], item_categories.id)"

    report title: "Inventory valuation", description: "Value of stock by location and category (quantity × cost).",
           filters: %i[location_id category_id]

    def columns
      [ Column.new(key: :location, label: "Location"), Column.new(key: :category, label: "Category"),
        Column.new(key: :items, label: "Items", type: :integer), Column.new(key: :quantity, label: "Quantity (mixed units)", type: :quantity),
        Column.new(key: :value, label: "Value", type: :money, cost: true) ]
    end

    def query
      scope = StockLevel.where(organization:, location_id: location_scope_ids).where.not(quantity: 0)
                        .joins(:location, :item).joins(TOP_CATEGORY)
                        .merge(Item.active)
      scope = filter_items(scope)
      scope.group("locations.id", "locations.ancestor_ids", "categories.name")
           .select("locations.id AS location_id, categories.name AS category_name, COUNT(DISTINCT stock_levels.item_id) AS item_count, " \
                   "SUM(stock_levels.quantity) AS total_quantity, SUM(stock_levels.quantity * COALESCE(items.cost, 0)) AS total_value")
           .order(Arel.sql("locations.ancestor_ids || ARRAY[locations.id]"), "categories.name")
    end

    # By the location's path: "Shelf A" alone repeats in every aisle.
    def rows(limit: nil)
      records = (limit ? query.limit(limit) : query).to_a
      paths = Location.path_names(organization.locations.where(id: records.map(&:location_id)))
      records.map { |r| row(r, paths) }
    end

    def row(r, paths = Location.path_names(organization.locations.where(id: r.location_id)))
      { location: paths[r.location_id], category: r.category_name || "Uncategorized", items: r.item_count, quantity: r.total_quantity.to_d, value: r.total_value.to_d }
    end

    def each_row(**, &) = rows.each(&)
    def summary = show_cost? ? { "Total value" => [ query.to_a.sum { |r| r.total_value.to_d }, :money ] } : nil
  end
end
