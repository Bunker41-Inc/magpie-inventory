module Reports
  # Count accuracy and differences' Differences view (ADR-069): every adjustment a completed count made.
  class CountVariance < Base
    report title: "Count differences", description: "Differences found in completed counts.", filters: %i[date_from date_to location_id stock_count_id], group: "Counts"

    def columns
      [ Column.new(key: :count, label: "Count"), Column.new(key: :completed, label: "Completed", type: :date), Column.new(key: :item, label: "Item"),
        Column.new(key: :location, label: "Location"), Column.new(key: :change, label: "Adjustment", type: :delta),
        Column.new(key: :value, label: "Value", type: :money, cost: true), Column.new(key: :user, label: "Approved by") ]
    end

    def query
      scope = StockMovement.where(organization:, reason: "count_adjustment", location_id: location_scope_ids)
                           .joins(:stock_transaction).where(stock_transactions: { source_type: "StockCount" })
                           .preload(:item, :location, stock_transaction: [ :user, :source ])
      scope = scope.where(created_at: date_range) if date_range
      scope = scope.where(stock_transactions: { source_id: filters[:stock_count_id] }) if filters[:stock_count_id]
      scope.order(created_at: :desc, id: :desc)
    end

    def row(m)
      count = m.stock_transaction.source
      { count: count && "#{count.reference} #{count.name}", completed: m.created_at.to_date, item: m.item.name, location: m.location.path_name,
        change: m.quantity_delta, value: m.unit_cost && m.quantity_delta * m.unit_cost, user: m.stock_transaction.user&.name,
        unit: m.item.unit_label, links: { count:, item: m.item }.compact }
    end
  end
end
