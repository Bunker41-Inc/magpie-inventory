module Counts
  # Reconciles each line against the ledger (ADR-013):
  #
  #   moved_before_count = Σ movements in (snapshot_at, counted_at]
  #   book_at_count      = expected_quantity + moved_before_count
  #   variance           = counted_quantity − book_at_count
  #   moved_after_count  = Σ movements after counted_at (already in live stock, preserved)
  #   moved_while_counting: any movement between the line's first and last entry —
  #                          the count may or may not include it, so a person decides.
  #
  # A line needs attention when its variance exceeds the organization's
  # tolerance or stock moved while it was being counted.
  class Analysis
    Row = Data.define(:line, :moved_before_count, :moved_after_count, :moved_while_counting, :book_at_count, :variance, :tolerance) do
      def counted? = line.counted?
      def variance? = counted? && variance.nonzero?
      def needs_attention? = counted? && (variance.abs > tolerance || moved_while_counting)
      def resolved? = line.resolution.present?
      def unresolved? = needs_attention? && !resolved?
      def live_quantity = line.expected_quantity + moved_before_count + moved_after_count
      # Far from what was expected (Counts::FarOff): worth a second look, or a recount.
      def far_off = counted? ? FarOff.call(line.counted_quantity, book_at_count) : nil

      # What completion will do to stock for this line.
      def adjustment(uncounted_policy)
        if counted?
          return BigDecimal(0) if line.resolution == "keep"
          return BigDecimal(0) if needs_attention? && line.resolution != "adjust"
          variance
        elsif uncounted_policy == "zero"
          -live_quantity
        else
          BigDecimal(0)
        end
      end
    end

    def self.for(count) = new(count)

    def initialize(count)
      @count = count
    end

    def rows
      @rows ||= begin
        lines = @count.lines.includes(:location, :lot, :last_counted_by, item: :unit).to_a
        sums = movement_sums
        tolerance = @count.organization.count_variance_tolerance || 0
        lines.map do |line|
          s = sums[line.id] || {}
          before = s[:before] || 0
          book = line.expected_quantity + before
          variance = line.counted_quantity ? line.counted_quantity - book : BigDecimal(0)
          Row.new(line:, moved_before_count: before, moved_after_count: s[:after] || 0,
                  moved_while_counting: s[:during] || false, book_at_count: book, variance:, tolerance:)
        end.sort_by { |r| [ r.line.location.name.downcase, r.line.item.name.downcase ] }
      end
    end

    def unresolved = rows.select(&:unresolved?)
    def needing_attention = rows.select(&:needs_attention?)
    def with_variance = rows.select(&:variance?)
    def uncounted = rows.reject(&:counted?)

    def summary
      {
        lines: rows.size, counted: rows.count(&:counted?), uncounted: uncounted.size,
        variances: with_variance.size, attention: needing_attention.size, unresolved: unresolved.size,
        net_variance_value: with_variance.sum { |r| r.variance * (r.line.item.cost || 0) }
      }
    end

    private

    def movement_sums
      return {} if @count.snapshot_at.nil?
      sql = StockCount.sanitize_sql([ <<~SQL, { count_id: @count.id, org: @count.organization_id, snapshot: @count.snapshot_at, completion: @count.completion_transaction_id || 0 } ])
        SELECT cl.id,
          COALESCE(SUM(m.quantity_delta) FILTER (WHERE cl.counted_at IS NULL OR m.created_at <= cl.counted_at), 0) AS before_count,
          COALESCE(SUM(m.quantity_delta) FILTER (WHERE cl.counted_at IS NOT NULL AND m.created_at > cl.counted_at), 0) AS after_count,
          COALESCE(BOOL_OR(cl.first_counted_at IS NOT NULL AND m.created_at > cl.first_counted_at AND m.created_at <= cl.counted_at), false) AS during
        FROM stock_count_lines cl
        JOIN stock_movements m
          ON m.organization_id = cl.organization_id AND m.item_id = cl.item_id AND m.location_id = cl.location_id
         AND m.lot_id IS NOT DISTINCT FROM cl.lot_id AND m.created_at > :snapshot AND m.stock_transaction_id <> :completion
        WHERE cl.stock_count_id = :count_id AND cl.organization_id = :org
        GROUP BY cl.id
      SQL
      ActiveRecord::Base.connection.select_all(sql).to_a.to_h do |r|
        [ r["id"], { before: BigDecimal(r["before_count"].to_s), after: BigDecimal(r["after_count"].to_s), during: ActiveModel::Type::Boolean.new.cast(r["during"]) } ]
      end
    end
  end
end
