# Six reports (ADR-069): locations, transfers, waste, count differences and the
# accuracy trend became views of other reports, and dead stock the Inactive
# view of usage. Saved views and background exports of them now name the
# report and the view. The audit log and user activity keep their keys (they
# moved to Settings); anything else that no longer exists is deleted.
class FoldReportsIntoSix < ActiveRecord::Migration[8.1]
  # Old key => [new key, view].
  MOVED = {
    "locations" => %w[inventory_summary locations], "transfers" => %w[movements transfers], "waste" => %w[movements waste],
    "count_variance" => %w[count_accuracy differences], "accuracy_trend" => %w[count_accuracy trend]
  }.freeze
  KEYS = %w[inventory_summary valuation low_stock movements count_accuracy usage purchase_orders checkouts jobs audit_log user_activity].freeze
  FULL_EXPORTS = %w[full_archive full_inventory].freeze

  class SavedReport < ActiveRecord::Base
    self.table_name = "saved_reports"
  end

  class Export < ActiveRecord::Base
    self.table_name = "exports"
  end

  def up
    [ [ SavedReport, :report_key ], [ Export, :kind ] ].each do |model, column|
      model.where(column => MOVED.keys).find_each do |row|
        key, view = MOVED.fetch(row[column])
        row.update_columns(column => key, filters: row.filters.merge("view" => view))
      end
      # Dead stock: usage's "Not used in the period", by default the last 30 days.
      model.where(column => "usage").where("filters ->> 'kind' = 'unused'").find_each do |row|
        from = Date.iso8601(row.filters["date_from"].to_s) rescue nil
        days = from ? [ (Date.current - from).to_i, 1 ].max : 30
        row.update_columns(filters: row.filters.except("date_from", "date_to").merge("view" => "inactive", "days" => days.to_s))
      end
    end
    SavedReport.where.not(report_key: KEYS).delete_all
    Export.where.not(kind: KEYS + FULL_EXPORTS).delete_all
  end

  def down
    [ [ SavedReport, :report_key ], [ Export, :kind ] ].each do |model, column|
      MOVED.each do |old, (key, view)|
        model.where(column => key).where("filters ->> 'view' = ?", view).find_each { |row| row.update_columns(column => old, filters: row.filters.except("view")) }
      end
      model.where(column => "usage").where("filters ->> 'view' = 'inactive'").find_each do |row|
        row.update_columns(filters: row.filters.except("view", "days").merge("kind" => "unused"))
      end
    end
  end
end
