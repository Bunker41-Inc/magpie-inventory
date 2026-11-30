namespace :counts do
  desc "Record accuracy and adjustment results (per count and per line) for counts completed before they were stored"
  task backfill_results: :environment do
    lines_missing = StockCountLine.where(matched: nil, status: "counted").select(:stock_count_id)
    scope = StockCount.where(status: "completed").where(matched_lines_count: nil).or(StockCount.where(status: "completed", id: lines_missing))
    total = scope.count
    scope.find_each { |count| Counts::Results.backfill!(count) }
    puts "Recorded results for #{total} completed #{'count'.pluralize(total)}."
  end
end
