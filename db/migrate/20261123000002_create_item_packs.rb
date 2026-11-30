class CreateItemPacks < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ]
  end

  # How an item comes packed ("Case" of 12), for counting in packs and as the
  # default on purchase order lines (ADR-026). Stock stays in the item's own
  # unit; a pack only multiplies what's entered or scanned.
  def change
    create_table :item_packs do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.string :name, null: false
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.boolean :for_ordering, null: false, default: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :item_packs, [ :organization_id, :id ], unique: true
    add_index :item_packs, "organization_id, item_id, lower(name)", unique: true, name: "index_item_packs_uniqueness"
    add_index :item_packs, [ :organization_id, :item_id ], unique: true, where: "for_ordering", name: "index_item_packs_one_for_ordering"
    tenant_fk :item_packs, :items, column: :item_id
    add_check_constraint :item_packs, "quantity > 0 AND quantity <> 1", name: "item_packs_quantity_check"

    # A barcode printed on a pack (a case's own GTIN): scanning it counts one pack.
    add_column :item_barcodes, :item_pack_id, :bigint
    tenant_fk :item_barcodes, :item_packs, column: :item_pack_id

    # What was counted in packs, for the record: { "<pack id>" => packs, "each" => loose units }.
    add_column :stock_count_entries, :packs, :jsonb, null: false, default: {}
  end
end
