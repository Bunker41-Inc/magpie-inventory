# Each counted line's result, recorded when its count is completed, so
# accuracy can be broken down by location and category (Reports::AccuracyTrend).
# NULL until then, and for lines that weren't counted.
class AddMatchedToStockCountLines < ActiveRecord::Migration[8.1]
  def change
    add_column :stock_count_lines, :matched, :boolean
  end
end
