class CreateAdjustmentRequests < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete: on_delete
  end

  # A stock change waiting for approval. Nothing touches stock until an
  # approver accepts it; approval posts one ledger transaction (linked back
  # here). "Set" requests are stored as the difference seen at request time,
  # so movements made while the request waits are preserved (ADR-013).
  def change
    create_table :adjustment_requests do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :number, null: false
      t.string :status, null: false, default: "pending"
      t.bigint :item_id, null: false
      t.bigint :location_id, null: false
      t.bigint :lot_id
      t.bigint :job_id
      t.string :change, null: false
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.decimal :quantity_before, precision: 18, scale: 4, null: false
      t.decimal :quantity_change, precision: 18, scale: 4, null: false
      t.string :reason, null: false
      t.text :note
      t.string :lot_number
      t.date :lot_expires_on
      t.string :serial_numbers, array: true, null: false, default: []
      t.bigint :item_unit_ids, array: true, null: false, default: []
      t.string :source, null: false, default: "web"
      t.string :idempotency_key, null: false
      t.references :requested_by, null: false, foreign_key: { to_table: :users }, index: false
      t.references :decided_by, foreign_key: { to_table: :users }, index: false
      t.datetime :decided_at
      t.text :decision_note
      t.bigint :stock_transaction_id
      t.timestamps
    end

    add_index :adjustment_requests, [ :organization_id, :id ], unique: true
    add_index :adjustment_requests, [ :organization_id, :number ], unique: true
    add_index :adjustment_requests, [ :organization_id, :idempotency_key ], unique: true, name: "index_adjustment_requests_idempotency"
    add_index :adjustment_requests, [ :organization_id, :status, :created_at ]
    add_index :adjustment_requests, [ :organization_id, :requested_by_id, :created_at ]
    add_index :adjustment_requests, [ :organization_id, :item_id ], where: "status = 'pending'", name: "index_adjustment_requests_pending_by_item"

    tenant_fk :adjustment_requests, :items, column: :item_id
    tenant_fk :adjustment_requests, :locations, column: :location_id
    tenant_fk :adjustment_requests, :lots, column: :lot_id
    tenant_fk :adjustment_requests, :stock_transactions, column: :stock_transaction_id

    # On a composite key, plain ON DELETE SET NULL would also null
    # organization_id (NOT NULL). PostgreSQL 15+ can null just the reference.
    reversible do |dir|
      dir.up do
        execute <<~SQL
          ALTER TABLE adjustment_requests ADD CONSTRAINT fk_adjustment_requests_job
            FOREIGN KEY (organization_id, job_id) REFERENCES jobs (organization_id, id) ON DELETE SET NULL (job_id);
          ALTER TABLE stock_counts DROP CONSTRAINT fk_rails_a64121a015;
          ALTER TABLE stock_counts ADD CONSTRAINT fk_stock_counts_count_template
            FOREIGN KEY (organization_id, count_template_id) REFERENCES count_templates (organization_id, id) ON DELETE SET NULL (count_template_id);
        SQL
      end
      dir.down do
        execute <<~SQL
          ALTER TABLE stock_counts DROP CONSTRAINT fk_stock_counts_count_template;
          ALTER TABLE stock_counts ADD CONSTRAINT fk_rails_a64121a015
            FOREIGN KEY (organization_id, count_template_id) REFERENCES count_templates (organization_id, id) ON DELETE SET NULL;
        SQL
      end
    end

    add_check_constraint :adjustment_requests, "status IN ('pending', 'approved', 'rejected', 'cancelled')", name: "adjustment_requests_status_check"
    add_check_constraint :adjustment_requests, "change IN ('add', 'remove', 'set')", name: "adjustment_requests_change_check"
    add_check_constraint :adjustment_requests, "source IN ('web', 'api', 'offline', 'item_create')", name: "adjustment_requests_source_check"
    add_check_constraint :adjustment_requests, "quantity_change <> 0", name: "adjustment_requests_nonzero_check"
    add_check_constraint :adjustment_requests, "status = 'pending' OR decided_at IS NOT NULL", name: "adjustment_requests_decided_check"
    add_check_constraint :adjustment_requests, "status <> 'approved' OR stock_transaction_id IS NOT NULL", name: "adjustment_requests_approved_check"
  end
end
