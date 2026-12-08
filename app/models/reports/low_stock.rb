module Reports
  # Items at or below a minimum: the organization-wide one on the item, and
  # each location's (ADR-025; stock in sublocations counts). Short lists, so
  # rows are built in memory and sorted by how far below the minimum they are.
  class LowStock < Base
    report title: "Low and out of stock", description: "Items at or below their minimum, for all locations or one, with what to reorder.",
           filters: %i[location_id folder_id category_id vendor_id tag_id]

    def columns
      [ Column.new(key: :name, label: "Item"), Column.new(key: :sku, label: "SKU", type: :code), Column.new(key: :location, label: "Location"),
        Column.new(key: :vendor, label: "Vendor"), Column.new(key: :quantity, label: "On hand", type: :quantity),
        Column.new(key: :min, label: "Minimum", type: :quantity), Column.new(key: :reorder, label: "Reorder", type: :quantity),
        Column.new(key: :status, label: "Status", type: :status) ]
    end

    def query = filter_items(organization.items.active.low_stock.includes(:vendor)).order(Arel.sql("quantity_on_hand - min_quantity"), :name)

    def rows(limit: nil) = limit ? all_rows.first(limit) : all_rows
    def each_row(**, &) = all_rows.each(&)
    def count = all_rows.size

    private

    def all_rows
      @all_rows ||= (organization_rows + location_rows).sort_by { |r| [ r[:quantity] - r[:min], r[:name].to_s.downcase ] }
    end

    # The organization-wide minimum is about every location, so it is left
    # out when the report is filtered to one.
    def organization_rows
      return [] if filters[:location_id]
      query.map do |item|
        { name: item.name, sku: item.sku, location: "All locations", vendor: item.vendor&.name, quantity: item.quantity_on_hand, min: item.min_quantity,
          reorder: item.reorder_quantity || reorder_for(item.min_quantity, item.quantity_on_hand), status: item.out_of_stock? ? "Out of stock" : "Low stock",
          unit: item.unit_label, links: { name: item } }
      end
    end

    def location_rows
      levels = organization.reorder_levels.current.below_minimum.with_on_hand.where(location_id: location_scope_ids)
      levels = levels.where(item_id: filter_items(organization.items.active).select(:id))
      levels.includes(:location, item: :vendor).map do |level|
        item = level.item
        { name: item.name, sku: item.sku, location: level.location.path_name, vendor: item.vendor&.name, quantity: level.on_hand, min: level.min_quantity,
          reorder: level.suggested_quantity, status: level.out? ? "Out of stock" : "Low stock", unit: item.unit_label, links: { name: item } }
      end
    end

    # At the minimum (low, not short): order enough to get back to it, at least the minimum.
    def reorder_for(min, on_hand)
      short = (min - on_hand).clamp(0, nil)
      short.positive? ? short : min
    end
  end
end
