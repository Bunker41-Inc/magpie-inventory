class CreatePurchasing < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete: on_delete
  end

  def change
    create_table :purchase_orders do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :number, null: false
      t.bigint :vendor_id, null: false
      t.bigint :ship_to_location_id
      t.string :status, null: false, default: "draft"
      t.string :currency, null: false, limit: 3
      t.decimal :tax, precision: 15, scale: 4, null: false, default: 0
      t.decimal :shipping, precision: 15, scale: 4, null: false, default: 0
      t.decimal :discount, precision: 15, scale: 4, null: false, default: 0
      t.date :expected_on
      t.text :notes
      t.text :vendor_notes
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      t.references :submitted_by, foreign_key: { to_table: :users }, index: false
      t.references :approved_by, foreign_key: { to_table: :users }, index: false
      t.datetime :submitted_at
      t.datetime :approved_at
      t.datetime :ordered_at
      t.datetime :received_at
      t.datetime :closed_at
      t.datetime :cancelled_at
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_index :purchase_orders, [ :organization_id, :id ], unique: true
    add_index :purchase_orders, [ :organization_id, :number ], unique: true
    add_index :purchase_orders, [ :organization_id, :status ]
    tenant_fk :purchase_orders, :vendors, column: :vendor_id
    tenant_fk :purchase_orders, :locations, column: :ship_to_location_id
    add_check_constraint :purchase_orders,
      "status IN ('draft', 'pending_approval', 'approved', 'ordered', 'partially_received', 'received', 'closed', 'cancelled')",
      name: "purchase_orders_status_check"

    create_table :purchase_order_lines do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :purchase_order_id, null: false
      t.bigint :item_id, null: false
      t.decimal :quantity_ordered, precision: 18, scale: 4, null: false
      t.decimal :quantity_received, precision: 18, scale: 4, null: false, default: 0
      t.decimal :unit_cost, precision: 15, scale: 4, null: false, default: 0
      t.decimal :units_per_package, precision: 18, scale: 4, null: false, default: 1
      t.string :vendor_sku
      t.text :notes
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :purchase_order_lines, [ :organization_id, :id ], unique: true
    add_index :purchase_order_lines, [ :purchase_order_id, :position ]
    add_index :purchase_order_lines, [ :organization_id, :item_id ]
    tenant_fk :purchase_order_lines, :purchase_orders, column: :purchase_order_id, on_delete: :cascade
    tenant_fk :purchase_order_lines, :items, column: :item_id
    add_check_constraint :purchase_order_lines, "quantity_ordered > 0", name: "po_lines_ordered_check"
    add_check_constraint :purchase_order_lines, "quantity_received >= 0", name: "po_lines_received_check"
    add_check_constraint :purchase_order_lines, "units_per_package > 0", name: "po_lines_package_check"

    create_table :receipts do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :purchase_order_id, null: false
      t.bigint :location_id, null: false
      t.string :idempotency_key, null: false
      t.references :received_by, foreign_key: { to_table: :users }, index: false
      t.bigint :stock_transaction_id
      t.text :notes
      t.datetime :received_at, null: false
      t.timestamps
    end
    add_index :receipts, [ :organization_id, :id ], unique: true
    add_index :receipts, [ :organization_id, :idempotency_key ], unique: true
    add_index :receipts, [ :organization_id, :purchase_order_id ]
    tenant_fk :receipts, :purchase_orders, column: :purchase_order_id
    tenant_fk :receipts, :locations, column: :location_id
    tenant_fk :receipts, :stock_transactions, column: :stock_transaction_id

    create_table :receipt_lines do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :receipt_id, null: false
      t.bigint :purchase_order_line_id, null: false
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.bigint :lot_id
      t.timestamps
    end
    add_index :receipt_lines, [ :organization_id, :receipt_id ]
    tenant_fk :receipt_lines, :receipts, column: :receipt_id, on_delete: :cascade
    tenant_fk :receipt_lines, :purchase_order_lines, column: :purchase_order_line_id
    tenant_fk :receipt_lines, :lots, column: :lot_id
    add_check_constraint :receipt_lines, "quantity > 0", name: "receipt_lines_quantity_check"
  end
end
