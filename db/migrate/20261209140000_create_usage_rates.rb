# How fast each item is used (ADR-078), worked out from the stock ledger by Inventory::Forecast and kept here so the
# item list can sort and filter by when things run out. One row per item (location_id null) and per place with its own
# minimum, only for what was used in the window or in the same weeks last year. Rebuilt every night and after a use.
class CreateUsageRates < ActiveRecord::Migration[8.1]
  def change
    create_table :usage_rates do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.bigint :location_id
      t.decimal :daily_rate, precision: 18, scale: 6 # null: not enough history yet
      t.decimal :used, precision: 18, scale: 4, null: false, default: 0
      t.integer :uses, null: false, default: 0
      t.integer :history_days, null: false, default: 0
      t.datetime :last_used_at
      t.decimal :last_year_used, precision: 18, scale: 4 # the coming weeks, a year ago; null without a year of history
      t.integer :last_year_uses
      t.datetime :computed_at, null: false
    end
    add_index :usage_rates, %i[organization_id item_id location_id], unique: true, nulls_not_distinct: true, name: "index_usage_rates_uniqueness"
    add_foreign_key :usage_rates, :items, column: %i[organization_id item_id], primary_key: %i[organization_id id], on_delete: :cascade
    add_foreign_key :usage_rates, :locations, column: %i[organization_id location_id], primary_key: %i[organization_id id], on_delete: :cascade
    add_check_constraint :usage_rates, "daily_rate IS NULL OR daily_rate >= 0", name: "usage_rates_daily_rate_check"
  end
end
