class CreateStockCounts < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete: on_delete
  end

  def change
    create_table :count_templates do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.string :count_type, null: false, default: "partial"
      t.jsonb :scope, null: false, default: {}
      t.boolean :blind, null: false, default: false
      t.string :frequency, null: false, default: "monthly"
      t.integer :interval, null: false, default: 1
      t.integer :cycle_size
      t.date :next_run_on, null: false
      t.bigint :assignee_user_ids, array: true, null: false, default: []
      t.boolean :active, null: false, default: true
      t.datetime :last_run_at
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      t.timestamps
    end
    add_index :count_templates, [ :organization_id, :id ], unique: true
    add_index :count_templates, [ :active, :next_run_on ]
    add_check_constraint :count_templates, "frequency IN ('daily', 'weekly', 'monthly')", name: "count_templates_frequency_check"
    add_check_constraint :count_templates, "interval BETWEEN 1 AND 52", name: "count_templates_interval_check"

    create_table :stock_counts do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :number, null: false
      t.string :name, null: false
      t.string :status, null: false, default: "draft"
      t.string :count_type, null: false, default: "partial"
      t.jsonb :scope, null: false, default: {}
      t.boolean :blind, null: false, default: false
      t.date :due_on
      t.text :notes
      t.datetime :snapshot_at
      t.datetime :started_at
      t.datetime :submitted_at
      t.datetime :completed_at
      t.datetime :voided_at
      t.text :void_reason
      t.string :uncounted_policy
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      t.references :completed_by, foreign_key: { to_table: :users }, index: false
      t.bigint :recount_of_id
      t.bigint :count_template_id
      t.bigint :completion_transaction_id
      t.integer :lines_count, null: false, default: 0
      t.integer :counted_lines_count, null: false, default: 0
      t.timestamps
    end
    add_index :stock_counts, [ :organization_id, :id ], unique: true
    add_index :stock_counts, [ :organization_id, :number ], unique: true
    add_index :stock_counts, [ :organization_id, :status ]
    tenant_fk :stock_counts, :stock_counts, column: :recount_of_id
    tenant_fk :stock_counts, :count_templates, column: :count_template_id, on_delete: :nullify
    tenant_fk :stock_counts, :stock_transactions, column: :completion_transaction_id
    add_check_constraint :stock_counts, "status IN ('draft', 'in_progress', 'in_review', 'completed', 'voided')", name: "stock_counts_status_check"
    add_check_constraint :stock_counts, "count_type IN ('full', 'partial', 'cycle', 'recount')", name: "stock_counts_type_check"
    add_check_constraint :stock_counts, "uncounted_policy IS NULL OR uncounted_policy IN ('keep', 'zero')", name: "stock_counts_uncounted_check"

    create_table :stock_count_lines do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :stock_count_id, null: false
      t.bigint :item_id, null: false
      t.bigint :location_id, null: false
      t.bigint :lot_id
      t.decimal :expected_quantity, precision: 18, scale: 4, null: false, default: 0
      t.decimal :counted_quantity, precision: 18, scale: 4
      t.integer :round, null: false, default: 1
      t.string :status, null: false, default: "pending"
      t.string :resolution
      t.text :resolution_note
      t.boolean :added_during_count, null: false, default: false
      t.datetime :first_counted_at
      t.datetime :counted_at
      t.references :last_counted_by, foreign_key: { to_table: :users }, index: false
      t.references :resolved_by, foreign_key: { to_table: :users }, index: false
      t.timestamps
    end
    add_index :stock_count_lines, [ :organization_id, :id ], unique: true
    add_index :stock_count_lines, [ :stock_count_id, :item_id, :location_id, :lot_id ], unique: true, nulls_not_distinct: true,
              name: "index_stock_count_lines_uniqueness"
    add_index :stock_count_lines, [ :stock_count_id, :status ]
    add_index :stock_count_lines, [ :stock_count_id, :location_id ]
    tenant_fk :stock_count_lines, :stock_counts, column: :stock_count_id, on_delete: :cascade
    tenant_fk :stock_count_lines, :items, column: :item_id
    tenant_fk :stock_count_lines, :locations, column: :location_id
    tenant_fk :stock_count_lines, :lots, column: :lot_id
    add_check_constraint :stock_count_lines, "status IN ('pending', 'counted', 'recount')", name: "stock_count_lines_status_check"
    add_check_constraint :stock_count_lines, "resolution IS NULL OR resolution IN ('adjust', 'keep')", name: "stock_count_lines_resolution_check"
    add_check_constraint :stock_count_lines, "counted_quantity IS NULL OR counted_quantity >= 0", name: "stock_count_lines_counted_check"

    # Append-only record of every count action. A line's counted quantity is
    # derived from the entries of its current round, so two people counting
    # the same item in different spots both contribute, and nothing is lost.
    create_table :stock_count_entries do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :stock_count_id, null: false
      t.bigint :stock_count_line_id, null: false
      t.references :user, null: false, foreign_key: true, index: false
      t.string :mode, null: false, default: "add"
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.integer :round, null: false
      t.string :source, null: false, default: "manual"
      t.string :client_uuid, null: false
      t.string :scanned_value
      t.bigint :item_unit_id
      t.string :device_id
      t.datetime :recorded_at, null: false
      t.datetime :created_at, null: false
    end
    add_index :stock_count_entries, [ :organization_id, :client_uuid ], unique: true, name: "index_stock_count_entries_idempotency"
    add_index :stock_count_entries, [ :stock_count_line_id, :round, :recorded_at ]
    add_index :stock_count_entries, [ :stock_count_id, :created_at ]
    tenant_fk :stock_count_entries, :stock_counts, column: :stock_count_id, on_delete: :cascade
    tenant_fk :stock_count_entries, :stock_count_lines, column: :stock_count_line_id, on_delete: :cascade
    tenant_fk :stock_count_entries, :item_units, column: :item_unit_id
    add_check_constraint :stock_count_entries, "mode IN ('add', 'set')", name: "stock_count_entries_mode_check"
    add_check_constraint :stock_count_entries, "source IN ('scan', 'manual', 'offline', 'import')", name: "stock_count_entries_source_check"
    add_check_constraint :stock_count_entries, "mode = 'add' OR quantity >= 0", name: "stock_count_entries_set_check"

    create_table :stock_count_assignments do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :stock_count_id, null: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :location_id
      t.timestamps
    end
    add_index :stock_count_assignments, [ :stock_count_id, :user_id, :location_id ], unique: true, nulls_not_distinct: true,
              name: "index_stock_count_assignments_uniqueness"
    add_index :stock_count_assignments, [ :organization_id, :user_id ]
    tenant_fk :stock_count_assignments, :stock_counts, column: :stock_count_id, on_delete: :cascade
    tenant_fk :stock_count_assignments, :locations, column: :location_id

    # Codes scanned during a count that matched nothing. They never change
    # stock; someone links them to an item, creates an item, or dismisses them.
    create_table :stock_count_unknown_scans do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :stock_count_id, null: false
      t.bigint :location_id
      t.references :user, null: false, foreign_key: true, index: false
      t.string :value, null: false
      t.decimal :quantity, precision: 18, scale: 4, null: false, default: 1
      t.string :status, null: false, default: "open"
      t.string :client_uuid, null: false
      t.bigint :resolved_item_id
      t.references :resolved_by, foreign_key: { to_table: :users }, index: false
      t.datetime :resolved_at
      t.timestamps
    end
    add_index :stock_count_unknown_scans, [ :organization_id, :client_uuid ], unique: true, name: "index_unknown_scans_idempotency"
    add_index :stock_count_unknown_scans, [ :stock_count_id, :status ]
    tenant_fk :stock_count_unknown_scans, :stock_counts, column: :stock_count_id, on_delete: :cascade
    tenant_fk :stock_count_unknown_scans, :locations, column: :location_id
    tenant_fk :stock_count_unknown_scans, :items, column: :resolved_item_id
    add_check_constraint :stock_count_unknown_scans, "status IN ('open', 'linked', 'created', 'dismissed')", name: "unknown_scans_status_check"

    reversible do |dir|
      dir.up do
        execute <<~SQL
          CREATE TRIGGER stock_count_entries_append_only
            BEFORE UPDATE OR DELETE ON stock_count_entries
            FOR EACH ROW EXECUTE FUNCTION magpie_reject_ledger_mutation();
        SQL
      end
      dir.down { execute "DROP TRIGGER IF EXISTS stock_count_entries_append_only ON stock_count_entries" }
    end
  end
end
