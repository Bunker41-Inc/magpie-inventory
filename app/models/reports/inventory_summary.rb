module Reports
  class InventorySummary < Base
    report title: "Inventory on hand", description: "Every item with how many you have and what it's worth, or what's in each location.",
           filters: %i[location_id folder_id category_id tag_id vendor_id]
    # Locations was a report of its own until ADR-069.
    views "items" => [ "By item", "InventorySummary" ], "locations" => [ "By location", "LocationSummary" ]

    def columns
      [ Column.new(key: :name, label: "Item"), Column.new(key: :sku, label: "SKU", type: :code), Column.new(key: :folder, label: "Folder"),
        Column.new(key: :category, label: "Category"), Column.new(key: :quantity, label: "Quantity", type: :quantity),
        Column.new(key: :unit, label: "Unit"), Column.new(key: :min, label: "Minimum", type: :quantity),
        Column.new(key: :cost, label: "Unit cost", type: :money, cost: true), Column.new(key: :value, label: "Value", type: :money, cost: true) ]
    end

    def query
      scope = filter_items(organization.items.active.includes(:folder, :category, :unit)).order(:name)
      if filters[:location_id] || membership.restricted_to_locations?
        scope = scope.joins(:stock_levels).where(stock_levels: { location_id: location_scope_ids })
                     .select("items.*, SUM(stock_levels.quantity) AS scoped_quantity").group("items.id")
      end
      scope
    end

    def row(item)
      qty = item.has_attribute?(:scoped_quantity) ? item.scoped_quantity.to_d : item.quantity_on_hand
      { name: item.name, sku: item.sku, folder: item.folder&.name, category: item.category&.name, quantity: qty, unit: item.unit_label,
        min: item.min_quantity, cost: item.cost, value: item.cost && qty * item.cost, links: { name: item } }
    end

    def count = query.reorder(nil).count(:all).then { |c| c.is_a?(Hash) ? c.size : c }

    def summary
      return nil unless show_cost?
      total = query.reorder(nil).to_a.sum { |i| (i.has_attribute?(:scoped_quantity) ? i.scoped_quantity.to_d : i.quantity_on_hand) * (i.cost || 0) }
      { "Total value" => [ total, :money ] }
    end
  end
end
