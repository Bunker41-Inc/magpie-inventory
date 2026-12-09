module Counts
  # What a completed count found, recorded at completion (stock keeps moving
  # afterwards, so recomputing later would drift).
  #
  # * Accuracy = counted lines whose records were right / counted lines.
  #   A line's record was right when the difference was within the
  #   organization's tolerance, or the reviewer kept the book quantity
  #   (deciding the count was wrong, not the record). Each counted line's
  #   result is kept on the line (`matched`) for accuracy by location and
  #   category (Reports::AccuracyTrend).
  # * Adjusted lines and values = what completion changed in stock, valued at
  #   each item's cost (items without a cost add nothing).
  module Results
    module_function

    def matched?(row) = row.variance.abs <= row.tolerance || row.line.resolution == "keep"

    def attributes(analysis, uncounted_policy)
      counted = analysis.rows.select(&:counted?)
      matched = counted.count { |row| matched?(row) }
      changes = analysis.rows.map { |row| [ row, row.adjustment(uncounted_policy) ] }.reject { |_, delta| delta.zero? }
      {
        matched_lines_count: matched,
        adjusted_lines_count: changes.size,
        net_adjustment_value: changes.sum(BigDecimal(0)) { |row, delta| delta * (row.line.item.cost || 0) },
        gross_adjustment_value: changes.sum(BigDecimal(0)) { |row, delta| delta.abs * (row.line.item.cost || 0) }
      }
    end

    # Stores each counted line's result, and its difference (counted less what was expected when it was counted), so
    # items that are often off can be found later (Counts::OftenOff, ADR-079).
    def record_lines!(analysis)
      counted = analysis.rows.select(&:counted?)
      right, wrong = counted.partition { |row| matched?(row) }
      StockCountLine.where(id: right.map { |row| row.line.id }).update_all(matched: true) if right.any?
      StockCountLine.where(id: wrong.map { |row| row.line.id }).update_all(matched: false) if wrong.any?
      counted.group_by(&:variance).each do |variance, rows|
        rows.each_slice(1_000) { |slice| StockCountLine.where(id: slice.map { |row| row.line.id }).update_all(variance:) }
      end
    end

    # For counts completed before results (or line results) were recorded.
    def backfill!(count)
      return unless count.completed?
      lines_missing = count.lines.where(status: "counted").where("matched IS NULL OR variance IS NULL").exists?
      return unless count.matched_lines_count.nil? || lines_missing
      analysis = Analysis.for(count)
      count.update_columns(attributes(analysis, count.uncounted_policy || "keep")) if count.matched_lines_count.nil?
      record_lines!(analysis) if lines_missing
    end
  end
end
