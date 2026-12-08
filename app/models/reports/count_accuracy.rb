module Reports
  # Results recorded when each count was completed (Counts::Results): how
  # often the records were right, and what the counts changed.
  class CountAccuracy < Base
    report title: "Count accuracy and differences", description: "How accurate your records were at each count, what each count changed, and the trend by site or category.",
           filters: %i[date_from date_to], group: "Counts"
    # Count differences and the accuracy trend were reports of their own until ADR-069.
    views "counts" => [ "By count", "CountAccuracy" ], "differences" => [ "Differences", "CountVariance" ], "trend" => [ "Trend", "AccuracyTrend" ]

    def columns
      [ Column.new(key: :completed, label: "Completed", type: :date), Column.new(key: :count, label: "Count"),
        Column.new(key: :scope, label: "What was counted"), Column.new(key: :counted, label: "Lines counted", type: :integer),
        Column.new(key: :matched, label: "Records right", type: :integer), Column.new(key: :accuracy, label: "Accuracy", type: :percent),
        Column.new(key: :adjusted, label: "Lines adjusted", type: :integer),
        Column.new(key: :net_value, label: "Net change", type: :money, cost: true),
        Column.new(key: :gross_value, label: "Total moved", type: :money, cost: true) ]
    end

    def query
      scope = organization.stock_counts.where(status: "completed").where.not(matched_lines_count: nil)
      scope = scope.where(completed_at: date_range) if date_range
      scope.order(completed_at: :desc, id: :desc)
    end

    def row(count)
      { completed: count.completed_at.in_time_zone(organization.zone).to_date, count: "#{count.reference} #{count.name}", scope: count.scope_description,
        counted: count.counted_lines_count, matched: count.matched_lines_count, accuracy: count.accuracy_percent, adjusted: count.adjusted_lines_count,
        net_value: count.net_adjustment_value, gross_value: count.gross_adjustment_value, links: { count: } }
    end

    # Across the counts shown: share of counted lines whose records were right.
    def summary
      counted, matched = query.reorder(nil).pick(Arel.sql("SUM(counted_lines_count)"), Arel.sql("SUM(matched_lines_count)"))
      return nil if counted.to_i.zero?
      { "Overall accuracy" => [ (matched * 100.0 / counted).round(1), :percent ], "Counts" => [ query.count, :integer ],
        "Lines counted" => [ counted.to_i, :integer ] }
    end
  end
end
