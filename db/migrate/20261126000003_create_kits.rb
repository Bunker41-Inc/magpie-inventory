class CreateKits < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete:
  end

  # Kits (ADR-034): items used together, taken out in one go: a full colour, a
  # facial, a brake job, a water-heater install.
  def change
    create_table :kits do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.text :notes
      t.datetime :archived_at
      t.timestamps
    end
    add_index :kits, [ :organization_id, :id ], unique: true
    add_index :kits, "organization_id, lower((name)::text)", unique: true, where: "archived_at IS NULL", name: "index_kits_on_org_and_lower_name"

    create_table :kit_lines do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :kit_id, null: false
      t.bigint :item_id, null: false
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :kit_lines, [ :kit_id, :item_id ], unique: true
    add_index :kit_lines, [ :organization_id, :item_id ]
    add_check_constraint :kit_lines, "quantity > 0", name: "kit_lines_quantity_positive"
    tenant_fk :kit_lines, :kits, column: :kit_id, on_delete: :cascade
    tenant_fk :kit_lines, :items, column: :item_id
  end
end
