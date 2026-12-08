module Reports
  # What was thrown out, damaged or lost (ADR-033, ADR-034): every write-off over a period (default the
  # last 30 days) with why, who and, for people who see costs, what it was
  # worth at the cost it left stock at. The summary adds it up by reason.
  # Stock movements' Waste and write-offs view (ADR-069).
  class Waste < Base
    DEFAULT_DAYS = 30

    report title: "Waste and write-offs", description: "What was thrown out, damaged or lost, why, by whom and what it cost.",
           filters: %i[date_from date_to kind location_id item_id user_id category_id], group: "Activity"

    def self.kind_label = "Why"
    def self.kind_options = StockMovement::WRITE_OFF_REASONS.map { |r| [ StockMovement::REASON_LABELS[r], r ] }

    def columns
      [ Column.new(key: :at, label: "When", type: :datetime), Column.new(key: :item, label: "Item"), Column.new(key: :location, label: "Location"),
        Column.new(key: :reason, label: "Why"), Column.new(key: :quantity, label: "Amount", type: :quantity),
        Column.new(key: :value, label: "Value", type: :money, cost: true), Column.new(key: :user, label: "By"), Column.new(key: :note, label: "Note") ]
    end

    def period_note
      return if date_range
      "No dates picked: showing the last #{DEFAULT_DAYS} days (#{period.begin.to_date.strftime('%b %-d')} – #{period.end.to_date.strftime('%b %-d')})."
    end

    def period = @period ||= date_range || (DEFAULT_DAYS.days.ago.beginning_of_day..Time.current)

    def query
      scope = StockMovement.where(organization:, location_id: location_scope_ids, created_at: period)
                           .where(reason: filters[:kind].presence_in(StockMovement::WRITE_OFF_REASONS) || StockMovement::WRITE_OFF_REASONS)
                           .joins(:item).includes(:item, :location, stock_transaction: :user)
      scope = scope.where(stock_transaction_id: StockTransaction.where(organization:, user_id: filters[:user_id]).select(:id)) if filters[:user_id]
      filter_items(scope).order(created_at: :desc, id: :desc)
    end

    def row(m)
      amount = -m.quantity_delta
      cost = m.unit_cost || m.item.cost
      { at: m.created_at, item: m.item.name, location: m.location.path_name, reason: m.reason_label, quantity: amount,
        value: (cost && amount * cost), user: m.stock_transaction.user&.name, note: m.stock_transaction.note,
        unit: m.item.unit_label, links: { item: m.item } }
    end

    # Value by reason for people who see costs; how many times otherwise.
    def summary
      totals = query.unscope(:order, :includes).group(:reason)
      if show_cost?
        values = totals.sum(Arel.sql("-stock_movements.quantity_delta * COALESCE(stock_movements.unit_cost, items.cost, 0)"))
        { "Value written off" => [ values.values.sum, :money ] }
          .merge(StockMovement::WRITE_OFF_REASONS.filter_map { |r| [ StockMovement::REASON_LABELS[r], [ values[r], :money ] ] if values[r] }.to_h)
      else
        counts = totals.count
        { "Times logged" => [ counts.values.sum, :integer ] }
          .merge(StockMovement::WRITE_OFF_REASONS.filter_map { |r| [ StockMovement::REASON_LABELS[r], [ counts[r], :integer ] ] if counts[r] }.to_h)
      end
    end
  end
end
