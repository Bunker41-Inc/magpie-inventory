# Pick lists are gone (ADR-071): no pick_lists, pick_list_lines or
# pick_list_line_units, and no reservations, which only pick lists made once
# jobs went (ADR-064). The module comes out of each organization's features,
# the picking permissions out of every role, and pick list numbering goes.
#
# History stays. stock_transactions and stock_movements are append-only, so a
# completed list's stock change keeps its "pick" kind and reason, and its
# source (source_type 'PickList') names a record that's gone, as audit events
# about pick lists do.
class RemovePickLists < ActiveRecord::Migration[8.1]
  def up
    drop_table :reservations
    drop_table :pick_list_line_units
    drop_table :pick_list_lines
    drop_table :pick_lists

    execute "DELETE FROM number_sequences WHERE key = 'pick_list'"
    # Nothing has raised alerts or sent notifications about pick lists; any left from an earlier build go.
    execute <<~SQL
      DELETE FROM notifications WHERE url_path LIKE '/pick_lists%'
        OR alert_id IN (SELECT id FROM alerts WHERE subject_type = 'PickList' OR url_path LIKE '/pick_lists%');
      DELETE FROM alerts WHERE subject_type = 'PickList' OR url_path LIKE '/pick_lists%';
    SQL
    execute <<~SQL
      UPDATE roles SET permissions = array_remove(array_remove(permissions, 'picking.perform'), 'picking.manage')
      WHERE permissions && ARRAY['picking.perform', 'picking.manage']::varchar[]
    SQL
    # The built-in Member role's description said it picks.
    execute <<~SQL
      UPDATE roles SET description = 'Adds items, updates stock, counts and checks items in and out.'
      WHERE system AND key = 'member' AND description = 'Adds items, updates stock, counts, picks and checks items in and out.'
    SQL
    execute <<~SQL
      UPDATE organizations SET settings = jsonb_set(settings, '{features}', (settings->'features') - 'pick_lists')
      WHERE jsonb_typeof(settings->'features') = 'array' AND settings->'features' ? 'pick_lists'
    SQL
  end

  # Puts the structure back, empty: lists, reservations, permissions and settings aren't restored.
  def down
    create_table :pick_lists do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :number, null: false
      t.string :name, null: false
      t.string :status, null: false, default: "draft"
      t.string :outcome, null: false, default: "deduct"
      t.bigint :destination_location_id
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
      t.string :job_reference, limit: 60
    end
    add_index :pick_lists, [ :organization_id, :id ], unique: true
    add_index :pick_lists, [ :organization_id, :number ], unique: true
    add_index :pick_lists, [ :organization_id, :status ]
    tenant_fk :pick_lists, :locations, column: :destination_location_id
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
      t.bigint :lot_id
    end
    add_index :pick_list_lines, [ :organization_id, :id ], unique: true
    add_index :pick_list_lines, [ :pick_list_id, :position ]
    add_index :pick_list_lines, [ :organization_id, :lot_id ], where: "lot_id IS NOT NULL"
    tenant_fk :pick_list_lines, :pick_lists, column: :pick_list_id, on_delete: :cascade
    tenant_fk :pick_list_lines, :items, column: :item_id
    tenant_fk :pick_list_lines, :locations, column: :location_id
    tenant_fk :pick_list_lines, :lots, column: :lot_id
    add_check_constraint :pick_list_lines, "quantity_requested > 0", name: "pick_lines_requested_check"
    add_check_constraint :pick_list_lines, "quantity_picked >= 0", name: "pick_lines_picked_check"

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

    create_table :reservations do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.bigint :location_id, null: false
      t.bigint :pick_list_id, null: false
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.string :status, null: false, default: "active"
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      t.timestamps
    end
    add_index :reservations, [ :organization_id, :item_id, :location_id ], where: "status = 'active'", name: "index_reservations_active"
    add_index :reservations, [ :organization_id, :pick_list_id ]
    tenant_fk :reservations, :items, column: :item_id
    tenant_fk :reservations, :locations, column: :location_id
    tenant_fk :reservations, :pick_lists, column: :pick_list_id, on_delete: :cascade
    add_check_constraint :reservations, "status IN ('active', 'released', 'fulfilled')", name: "reservations_status_check"
    add_check_constraint :reservations, "quantity > 0", name: "reservations_quantity_check"
  end

  private

  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete: on_delete
  end
end
