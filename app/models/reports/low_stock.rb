module Reports
  # Items at or below a minimum (ADR-074): the organization-wide one on the item, and each location's (ADR-025; stock
  # in sublocations counts). With purchase orders on, each row says what's on order for it and the order, and a row
  # whose shortfall open orders cover is On order rather than low or out. Short lists, so rows are built in memory and
  # sorted by how far below the minimum they are.
  class LowStock < Base
    report title: "Low and out of stock", description: "Items at or below their minimum, for all locations or one, with what to reorder.",
           filters: %i[location_id category_id vendor_id tag_id]

    def columns
      [ Column.new(key: :name, label: "Item"), Column.new(key: :sku, label: "SKU", type: :code), Column.new(key: :location, label: "Location"),
        Column.new(key: :vendor, label: "Vendor"), Column.new(key: :quantity, label: "On hand", type: :quantity),
        Column.new(key: :min, label: "Minimum", type: :quantity),
        *([ Column.new(key: :on_order, label: "On order", type: :quantity), Column.new(key: :order, label: "Order") ] if on_order.enabled?),
        Column.new(key: :reorder, label: "Reorder", type: :quantity), Column.new(key: :status, label: "Status", type: :status) ]
    end

    def query = filter_items(organization.items.active.low_stock.includes(:vendor, :unit)).order(Arel.sql("quantity_on_hand - min_quantity"), :name)

    def rows(limit: nil) = limit ? all_rows.first(limit) : all_rows
    def each_row(**, &) = all_rows.each(&)
    def count = all_rows.size

    # What the rows count, in one line: an item can have a row for all locations and one for a place.
    def explanation
      return if all_rows.empty?
      items = all_rows.map { |r| r[:links][:name].id }.uniq.size
      everywhere, places = @counted.values_at(:everywhere, :places)
      covered = all_rows.count { |r| r[:status] == "On order" }
      parts = [ "#{delimited(items)} #{items == 1 ? 'item' : 'items'} at or below a minimum: #{delimited(everywhere)} for all locations together, #{delimited(places)} at a single place" ]
      parts << "#{delimited(covered)} #{covered == 1 ? 'row is' : 'rows are'} already on order, so What to reorder leaves #{covered == 1 ? 'it' : 'them'} out" if covered.positive?
      "#{parts.join('. ')}."
    end

    private

    def on_order = @on_order ||= Purchasing::OnOrder.new(organization)
    def delimited(n) = ActiveSupport::NumberHelper.number_to_delimited(n)

    def all_rows
      @all_rows ||= begin
        items = organization_items
        levels = location_levels
        ids = (items.map(&:id) + levels.map(&:item_id)).uniq
        @totals = on_order.totals(ids)
        @entries = on_order.entries(ids)
        @incoming = on_order.at_locations(levels.map { |l| [ l.item_id, l.location_id ] })
        @counted = { everywhere: items.size, places: levels.size }
        (items.map { |item| organization_row(item) } + levels.map { |level| location_row(level) })
          .sort_by { |r| [ r[:quantity] - r[:min], r[:name].to_s.downcase ] }
      end
    end

    # The organization-wide minimum is about every location, so it is left
    # out when the report is filtered to one.
    def organization_items = filters[:location_id] ? [] : query.to_a

    def location_levels
      levels = organization.reorder_levels.current.below_minimum.with_on_hand.where(location_id: location_scope_ids)
      levels.where(item_id: filter_items(organization.items.active).select(:id)).includes(:location, item: %i[vendor unit]).to_a
    end

    def organization_row(item)
      coming = @totals[item.id] || 0
      row(item, nil, item.quantity_on_hand, item.min_quantity, item.reorder_quantity || reorder_for(item.min_quantity, item.quantity_on_hand), coming,
          @entries[item.id].to_a)
    end

    def location_row(level)
      coming = @incoming[[ level.item_id, level.location_id ]] || 0
      row(level.item, level.location, level.on_hand, level.min_quantity, level.suggested_quantity, coming, @entries[level.item_id].to_a.select { |e| e.for?(level.location) })
    end

    def row(item, place, quantity, min, reorder, coming, orders)
      covered = on_order.enabled? && quantity + coming > min
      status = if covered then "On order"
      elsif quantity <= 0 then "Out of stock"
      else "Low stock"
      end
      row = { name: item.name, sku: item.sku, location: place ? place.path_name : "All locations", vendor: item.vendor&.name, quantity:, min:,
              reorder: (covered ? nil : reorder), status:, unit: item.unit_label, links: { name: item } }
      return row unless on_order.enabled?
      first = orders.first
      order = first && [ first.reference, first.purchase_order.progress(organization.zone.today), ("and #{orders.size - 1} more" if orders.size > 1) ].compact.join(" · ")
      row.merge(on_order: (coming.positive? ? coming : nil), order:, links: { name: item, order: first&.purchase_order }.compact)
    end

    # At the minimum (low, not short): order enough to get back to it, at least the minimum.
    def reorder_for(min, on_hand)
      short = (min - on_hand).clamp(0, nil)
      short.positive? ? short : min
    end
  end
end
