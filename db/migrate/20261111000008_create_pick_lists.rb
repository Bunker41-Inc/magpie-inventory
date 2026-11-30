class CreatePickLists < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete: on_delete
  end

  def change
    create_table :pick_lists do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :number, null: false
      t.string :name, null: false
      t.string :status, null: false, default: "draft"
      t.string :outcome, null: false, default: "deduct"
      t.bigint :destination_location_id
      t.bigint :job_id
      t.string :destination
      t.references :assigned_to, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.date :due_on
      t.text :notes
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      t.bigint :completion_transaction_id
      t.datetime :readied_at
      t.datetime :started_at
      t.datetime :completed_at
      t.datetime :cancelled_at
      t.timestamps
    end
    add_index :pick_lists, [ :organization_id, :id ], unique: true
    add_index :pick_lists, [ :organization_id, :number ], unique: true
    add_index :pick_lists, [ :organization_id, :status ]
    tenant_fk :pick_lists, :locations, column: :destination_location_id
    tenant_fk :pick_lists, :jobs, column: :job_id
    tenant_fk :pick_lists, :stock_transactions, column: :completion_transaction_id
    add_check_constraint :pick_lists, "status IN ('draft', 'ready', 'picking', 'completed', 'cancelled')", name: "pick_lists_status_check"
    add_check_constraint :pick_lists, "outcome IN ('deduct', 'move')", name: "pick_lists_outcome_check"
    add_check_constraint :pick_lists, "outcome = 'deduct' OR destination_location_id IS NOT NULL", name: "pick_lists_destination_check"

    create_table :pick_list_lines do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :pick_list_id, null: false
      t.bigint :item_id, null: false
      t.bigint :location_id, null: false
      t.decimal :quantity_requested, precision: 18, scale: 4, null: false
      t.decimal :quantity_picked, precision: 18, scale: 4, null: false, default: 0
      t.string :shortage_reason
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :pick_list_lines, [ :organization_id, :id ], unique: true
    add_index :pick_list_lines, [ :pick_list_id, :position ]
    tenant_fk :pick_list_lines, :pick_lists, column: :pick_list_id, on_delete: :cascade
    tenant_fk :pick_list_lines, :items, column: :item_id
    tenant_fk :pick_list_lines, :locations, column: :location_id
    add_check_constraint :pick_list_lines, "quantity_requested > 0", name: "pick_lines_requested_check"
    add_check_constraint :pick_list_lines, "quantity_picked >= 0", name: "pick_lines_picked_check"

    tenant_fk :reservations, :pick_lists, column: :pick_list_id, on_delete: :cascade
  end
end
