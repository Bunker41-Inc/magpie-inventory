class CreateReorderLevels < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ]
  end

  # Minimum (and the usual reorder quantity) for one item at one location.
  # Stock at the location includes everything inside it, so a minimum on a
  # van covers its bins. The item's own min_quantity stays the
  # organization-wide minimum (ADR-025).
  def change
    create_table :reorder_levels do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.bigint :location_id, null: false
      t.decimal :min_quantity, precision: 18, scale: 4, null: false
      t.decimal :reorder_quantity, precision: 18, scale: 4
      t.timestamps
    end

    add_index :reorder_levels, [ :organization_id, :id ], unique: true
    add_index :reorder_levels, [ :organization_id, :item_id, :location_id ], unique: true, name: "index_reorder_levels_uniqueness"
    add_index :reorder_levels, [ :organization_id, :location_id ]
    tenant_fk :reorder_levels, :items, column: :item_id
    tenant_fk :reorder_levels, :locations, column: :location_id
    add_check_constraint :reorder_levels, "min_quantity >= 0", name: "reorder_levels_min_quantity_check"
    add_check_constraint :reorder_levels, "reorder_quantity IS NULL OR reorder_quantity > 0", name: "reorder_levels_reorder_quantity_check"
  end
end
