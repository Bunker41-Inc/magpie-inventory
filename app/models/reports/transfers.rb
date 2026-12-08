module Reports
  # Stock movements' Transfers view (ADR-069): one row per move, from and to.
  class Transfers < Base
    report title: "Transfers", description: "Stock moved between locations.", filters: %i[date_from date_to location_id item_id user_id], group: "Activity"

    def columns
      [ Column.new(key: :at, label: "When", type: :datetime), Column.new(key: :item, label: "Item"), Column.new(key: :from, label: "From"),
        Column.new(key: :to, label: "To"), Column.new(key: :quantity, label: "Quantity", type: :quantity), Column.new(key: :user, label: "By") ]
    end

    def query
      scope = StockMovement.where(organization:, reason: "transfer_out").includes(:item, :location, stock_transaction: [ :user, :stock_movements ])
      scope = scope.where(created_at: date_range) if date_range
      scope = scope.where(stock_transaction_id: StockMovement.where(organization:, location_id: location_scope_ids).select(:stock_transaction_id))
      scope = scope.where(stock_transaction_id: StockTransaction.where(organization:, user_id: filters[:user_id]).select(:id)) if filters[:user_id]
      filter_items(scope.joins(:item)).order(created_at: :desc, id: :desc)
    end

    def row(m)
      inbound = m.stock_transaction.stock_movements.find { |x| x.reason == "transfer_in" && x.item_id == m.item_id && x.item_unit_id == m.item_unit_id }
      { at: m.created_at, item: m.item.name, from: m.location.path_name, to: inbound&.location&.path_name, quantity: -m.quantity_delta, user: m.stock_transaction.user&.name,
        unit: m.item.unit_label, links: { item: m.item } }
    end
  end
end
