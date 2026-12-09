# Alerts that help (ADR-079).
#
# * Alerts say when they were dismissed and why they cleared, and there's one open or dismissed alert per key, so a
#   dismissed alert stays dismissed while the same condition lasts and comes back only when it gets worse or happens
#   again.
# * Notifications about alerts go out as one summary per kind: `notified_at` marks the alerts a summary has covered
#   (those already open were notified one by one, before), and a notification can say how many alerts it covers.
# * Each counted line of a completed count keeps its difference, so items that are often off can be found.
class AlertsThatHelp < ActiveRecord::Migration[8.1]
  def up
    add_column :alerts, :dismissed_at, :datetime
    add_column :alerts, :resolution, :string
    add_column :alerts, :notified_at, :datetime
    # Before, dismissing set resolved_at; the condition clearing is what resolves an alert now.
    execute <<~SQL.squish
      UPDATE alerts SET dismissed_at = COALESCE(resolved_at, updated_at), resolved_at = NULL WHERE status = 'dismissed'
    SQL
    execute "UPDATE alerts SET notified_at = triggered_at"
    # Dismissing used to let the same condition open a new alert the next day, so a key can have older dismissed alerts
    # beside a newer one. The newest carries on; the others are replaced (not counted as cleared).
    execute <<~SQL.squish
      UPDATE alerts a SET status = 'resolved', resolution = 'superseded', resolved_at = a.dismissed_at
      WHERE a.status = 'dismissed' AND EXISTS (
        SELECT 1 FROM alerts b WHERE b.organization_id = a.organization_id AND b.dedupe_key = a.dedupe_key
          AND b.id <> a.id AND (b.status = 'open' OR (b.status = 'dismissed' AND b.id > a.id)))
    SQL
    # One open or dismissed alert per condition (was: one open).
    remove_index :alerts, name: "index_alerts_open_dedupe"
    add_index :alerts, [ :organization_id, :dedupe_key ], unique: true, where: "status IN ('open', 'dismissed')", name: "index_alerts_current_dedupe"
    add_index :alerts, [ :organization_id, :resolved_at ], where: "status = 'resolved'", name: "index_alerts_cleared"
    add_index :alerts, :organization_id, where: "status = 'open' AND notified_at IS NULL", name: "index_alerts_to_notify"

    add_column :notifications, :alerts_count, :integer

    add_column :stock_count_lines, :variance, :decimal, precision: 18, scale: 4
    add_index :stock_count_lines, [ :organization_id, :item_id ], where: "matched IS NOT NULL", name: "index_stock_count_lines_results_by_item"
    # The difference each completed count found (Counts::Analysis): counted, less what was expected plus what moved
    # before the line was counted.
    execute <<~SQL.squish
      UPDATE stock_count_lines cl
      SET variance = cl.counted_quantity - cl.expected_quantity - COALESCE((
        SELECT SUM(m.quantity_delta) FROM stock_movements m
        WHERE m.organization_id = cl.organization_id AND m.item_id = cl.item_id AND m.location_id = cl.location_id
          AND m.lot_id IS NOT DISTINCT FROM cl.lot_id AND m.created_at > c.snapshot_at AND m.created_at <= cl.counted_at
          AND m.stock_transaction_id <> COALESCE(c.completion_transaction_id, 0)
      ), 0)
      FROM stock_counts c
      WHERE c.id = cl.stock_count_id AND c.status = 'completed' AND cl.counted_quantity IS NOT NULL
    SQL
  end

  def down
    remove_index :stock_count_lines, name: "index_stock_count_lines_results_by_item"
    remove_column :stock_count_lines, :variance
    remove_column :notifications, :alerts_count
    remove_index :alerts, name: "index_alerts_to_notify"
    remove_index :alerts, name: "index_alerts_cleared"
    remove_index :alerts, name: "index_alerts_current_dedupe"
    add_index :alerts, [ :organization_id, :dedupe_key ], unique: true, where: "status = 'open'", name: "index_alerts_open_dedupe"
    execute "UPDATE alerts SET resolved_at = dismissed_at WHERE status = 'dismissed'"
    remove_column :alerts, :notified_at
    remove_column :alerts, :resolution
    remove_column :alerts, :dismissed_at
  end
end
