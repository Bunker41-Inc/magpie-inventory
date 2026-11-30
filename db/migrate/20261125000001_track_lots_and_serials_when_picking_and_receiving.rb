class TrackLotsAndSerialsWhenPickingAndReceiving < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete:
  end

  # Lots and serial numbers on pick lists and receipts (ADR-030).
  def change
    # A lot-tracked line is picked from one lot, chosen first to expire first
    # when the list is made ready; the picker can change it.
    add_column :pick_list_lines, :lot_id, :bigint
    tenant_fk :pick_list_lines, :lots, column: :lot_id
    add_index :pick_list_lines, [ :organization_id, :lot_id ], where: "lot_id IS NOT NULL"

    # The serial units picked on a serialized line, one row each.
    create_table :pick_list_line_units do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :pick_list_line_id, null: false
      t.bigint :item_unit_id, null: false
      t.timestamps
    end
    add_index :pick_list_line_units, [ :pick_list_line_id, :item_unit_id ], unique: true
    add_index :pick_list_line_units, [ :organization_id, :item_unit_id ]
    tenant_fk :pick_list_line_units, :pick_list_lines, column: :pick_list_line_id, on_delete: :cascade
    tenant_fk :pick_list_line_units, :item_units, column: :item_unit_id

    # The serial units that arrived on a receipt line.
    add_column :receipt_lines, :item_unit_ids, :bigint, array: true, null: false, default: []
  end
end
