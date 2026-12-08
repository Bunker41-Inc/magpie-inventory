module Reports
  class Movements < Base
    report title: "Stock movements", description: "Every quantity change: who, what, where, why and when. Or only transfers, or only waste and write-offs.",
           filters: %i[date_from date_to location_id item_id user_id kind category_id tag_id], group: "Activity"
    # Transfers and waste were reports of their own until ADR-069; their rows and totals are unchanged.
    views "all" => [ "All changes", "Movements" ], "transfers" => [ "Transfers", "Transfers" ], "waste" => [ "Waste and write-offs", "Waste" ]

    def columns
      [ Column.new(key: :at, label: "When", type: :datetime), Column.new(key: :item, label: "Item"), Column.new(key: :location, label: "Location"),
        Column.new(key: :reason, label: "Reason"), Column.new(key: :change, label: "Change", type: :delta),
        Column.new(key: :after, label: "After", type: :quantity), Column.new(key: :user, label: "By"), Column.new(key: :note, label: "Note"),
        Column.new(key: :reference, label: "Ref", type: :code) ]
    end

    def query
      scope = StockMovement.where(organization:, location_id: location_scope_ids).joins(:item).includes(:item, :location, stock_transaction: :user)
      scope = scope.where(created_at: date_range) if date_range
      scope = scope.where(stock_transaction_id: StockTransaction.where(organization:, user_id: filters[:user_id]).select(:id)) if filters[:user_id]
      scope = scope.where(reason: filters[:kind]) if filters[:kind]
      filter_items(scope).order(created_at: :desc, id: :desc)
    end

    def row(m)
      { at: m.created_at, item: m.item.name, location: m.location.path_name, reason: m.reason_label, change: m.quantity_delta,
        after: m.quantity_after, user: m.stock_transaction.user&.name, note: m.stock_transaction.note, reference: "##{m.stock_transaction_id}",
        unit: m.item.unit_label, links: { item: m.item, reference: m.stock_transaction } }
    end

    # Reasons still recorded; old ones (StockMovement::HISTORY_REASONS) show on their rows.
    def self.kind_options = StockMovement::REASON_LABELS.slice(*Inventory::Ledger::REASONS).invert.to_a
  end
end
