# Results of a completed count, recorded once at completion so they don't
# drift as stock keeps moving (Counts::Results).
class AddResultsToStockCounts < ActiveRecord::Migration[8.1]
  def change
    change_table :stock_counts, bulk: true do |t|
      t.integer :matched_lines_count
      t.integer :adjusted_lines_count
      t.decimal :net_adjustment_value, precision: 18, scale: 4
      t.decimal :gross_adjustment_value, precision: 18, scale: 4
    end
  end
end
