class CreateStockLedger < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete: on_delete
  end

  def change
    create_table :stock_transactions do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.string :idempotency_key, null: false
      t.string :request_fingerprint, null: false
      t.references :user, foreign_key: true, index: false
      t.text :note
      t.bigint :job_id
      t.string :source_type
      t.bigint :source_id
      t.bigint :reversal_of_id
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.datetime :created_at, null: false
    end
    add_index :stock_transactions, [ :organization_id, :id ], unique: true
    add_index :stock_transactions, [ :organization_id, :idempotency_key ], unique: true, name: "index_stock_transactions_idempotency"
    add_index :stock_transactions, [ :organization_id, :occurred_at ]
    add_index :stock_transactions, [ :organization_id, :source_type, :source_id ], name: "index_stock_transactions_on_source"
    add_index :stock_transactions, [ :organization_id, :job_id ], where: "job_id IS NOT NULL"
    # A transaction can be reversed at most once.
    add_index :stock_transactions, [ :organization_id, :reversal_of_id ], unique: true, where: "reversal_of_id IS NOT NULL"
    tenant_fk :stock_transactions, :stock_transactions, column: :reversal_of_id
    add_check_constraint :stock_transactions,
      "kind IN ('adjustment', 'transfer', 'receipt', 'count', 'checkout', 'return', 'pick', 'import', 'reversal')",
      name: "stock_transactions_kind_check"

    create_table :stock_levels do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.bigint :location_id, null: false
      t.bigint :lot_id
      t.decimal :quantity, precision: 18, scale: 4, null: false, default: 0
      t.datetime :last_movement_at
      t.datetime :last_counted_at
      t.timestamps
    end
    add_index :stock_levels, [ :organization_id, :item_id, :location_id, :lot_id ], unique: true,
              nulls_not_distinct: true, name: "index_stock_levels_uniqueness"
    add_index :stock_levels, [ :organization_id, :location_id ]
    add_index :stock_levels, [ :organization_id, :id ], unique: true
    tenant_fk :stock_levels, :items, column: :item_id
    tenant_fk :stock_levels, :locations, column: :location_id
    tenant_fk :stock_levels, :lots, column: :lot_id

    create_table :stock_movements do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :stock_transaction_id, null: false
      t.bigint :item_id, null: false
      t.bigint :location_id, null: false
      t.bigint :lot_id
      t.bigint :item_unit_id
      t.string :reason, null: false
      t.decimal :quantity_delta, precision: 18, scale: 4, null: false
      t.decimal :quantity_after, precision: 18, scale: 4, null: false
      t.decimal :unit_cost, precision: 15, scale: 4
      t.datetime :created_at, null: false
    end
    add_index :stock_movements, [ :organization_id, :stock_transaction_id ]
    add_index :stock_movements, [ :organization_id, :item_id, :created_at ]
    add_index :stock_movements, [ :organization_id, :location_id, :created_at ]
    add_index :stock_movements, [ :organization_id, :created_at ]
    add_index :stock_movements, [ :organization_id, :item_unit_id ], where: "item_unit_id IS NOT NULL"
    tenant_fk :stock_movements, :stock_transactions, column: :stock_transaction_id
    tenant_fk :stock_movements, :items, column: :item_id
    tenant_fk :stock_movements, :locations, column: :location_id
    tenant_fk :stock_movements, :lots, column: :lot_id
    tenant_fk :stock_movements, :item_units, column: :item_unit_id
    add_check_constraint :stock_movements, "quantity_delta <> 0", name: "stock_movements_nonzero_check"
    add_check_constraint :stock_movements,
      "reason IN ('initial', 'receipt', 'usage', 'transfer_out', 'transfer_in', 'checkout', 'return', 'damage', " \
      "'loss', 'correction', 'count_adjustment', 'pick', 'reversal', 'import', 'found')",
      name: "stock_movements_reason_check"

    reversible do |dir|
      dir.up do
        # Ledger and audit rows are immutable. Deletes are only allowed while an
        # organization is being purged (SET LOCAL magpie.purging = 'on').
        execute <<~SQL
          CREATE OR REPLACE FUNCTION magpie_reject_ledger_mutation() RETURNS trigger AS $$
          BEGIN
            IF TG_OP = 'DELETE' AND current_setting('magpie.purging', true) = 'on' THEN
              RETURN OLD;
            END IF;
            RAISE EXCEPTION '% on % is not permitted: ledger rows are append-only', TG_OP, TG_TABLE_NAME
              USING ERRCODE = 'integrity_constraint_violation';
          END;
          $$ LANGUAGE plpgsql;

          CREATE TRIGGER stock_movements_append_only
            BEFORE UPDATE OR DELETE ON stock_movements
            FOR EACH ROW EXECUTE FUNCTION magpie_reject_ledger_mutation();

          CREATE TRIGGER stock_transactions_append_only
            BEFORE UPDATE OR DELETE ON stock_transactions
            FOR EACH ROW EXECUTE FUNCTION magpie_reject_ledger_mutation();

          CREATE TRIGGER audit_events_append_only
            BEFORE UPDATE OR DELETE ON audit_events
            FOR EACH ROW EXECUTE FUNCTION magpie_reject_ledger_mutation();
        SQL
      end
      dir.down do
        execute <<~SQL
          DROP TRIGGER IF EXISTS stock_movements_append_only ON stock_movements;
          DROP TRIGGER IF EXISTS stock_transactions_append_only ON stock_transactions;
          DROP TRIGGER IF EXISTS audit_events_append_only ON audit_events;
          DROP FUNCTION IF EXISTS magpie_reject_ledger_mutation();
        SQL
      end
    end
  end
end
