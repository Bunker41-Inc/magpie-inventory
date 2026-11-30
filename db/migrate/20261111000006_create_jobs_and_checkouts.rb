class CreateJobsAndCheckouts < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete: on_delete
  end

  def change
    # People who can hold equipment: team members or outside contacts (crew, contractors).
    create_table :people do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.string :email
      t.string :phone
      t.references :user, foreign_key: { on_delete: :nullify }, index: false
      t.text :notes
      t.datetime :archived_at
      t.timestamps
    end
    add_index :people, [ :organization_id, :id ], unique: true
    add_index :people, [ :organization_id, :user_id ], unique: true, where: "user_id IS NOT NULL"
    add_index :people, "organization_id, lower(name)", name: "index_people_on_org_lower_name"

    create_table :jobs do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :number, null: false
      t.string :name, null: false
      t.string :client_name
      t.bigint :location_id
      t.string :status, null: false, default: "planned"
      t.date :starts_on
      t.date :ends_on
      t.text :notes
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      t.timestamps
    end
    add_index :jobs, [ :organization_id, :id ], unique: true
    add_index :jobs, [ :organization_id, :number ], unique: true
    add_index :jobs, [ :organization_id, :status ]
    tenant_fk :jobs, :locations, column: :location_id
    add_check_constraint :jobs, "status IN ('planned', 'active', 'completed', 'cancelled')", name: "jobs_status_check"
    tenant_fk :stock_transactions, :jobs, column: :job_id

    create_table :checkouts do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.bigint :item_unit_id
      t.bigint :location_id, null: false
      t.bigint :person_id
      t.bigint :job_id
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.decimal :returned_quantity, precision: 18, scale: 4, null: false, default: 0
      t.decimal :lost_quantity, precision: 18, scale: 4, null: false, default: 0
      t.string :status, null: false, default: "out"
      t.datetime :checked_out_at, null: false
      t.datetime :due_at
      t.datetime :returned_at
      t.string :condition_out
      t.text :notes
      t.references :checked_out_by, foreign_key: { to_table: :users }, index: false
      t.bigint :checkout_transaction_id
      t.datetime :overdue_notified_at
      t.timestamps
    end
    add_index :checkouts, [ :organization_id, :id ], unique: true
    add_index :checkouts, [ :organization_id, :status, :due_at ]
    add_index :checkouts, [ :organization_id, :item_id ]
    add_index :checkouts, [ :organization_id, :person_id ]
    add_index :checkouts, [ :organization_id, :job_id ]
    tenant_fk :checkouts, :items, column: :item_id
    tenant_fk :checkouts, :item_units, column: :item_unit_id
    tenant_fk :checkouts, :locations, column: :location_id
    tenant_fk :checkouts, :people, column: :person_id
    tenant_fk :checkouts, :jobs, column: :job_id
    tenant_fk :checkouts, :stock_transactions, column: :checkout_transaction_id
    add_check_constraint :checkouts, "status IN ('out', 'partially_returned', 'returned', 'lost')", name: "checkouts_status_check"
    add_check_constraint :checkouts, "quantity > 0", name: "checkouts_quantity_check"
    add_check_constraint :checkouts, "returned_quantity + lost_quantity <= quantity", name: "checkouts_returned_check"
    add_check_constraint :checkouts, "person_id IS NOT NULL OR job_id IS NOT NULL", name: "checkouts_assignee_check"

    create_table :checkout_returns do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :checkout_id, null: false
      t.bigint :location_id, null: false
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.string :outcome, null: false, default: "returned"
      t.string :condition
      t.text :notes
      t.references :returned_by, foreign_key: { to_table: :users }, index: false
      t.bigint :stock_transaction_id
      t.datetime :created_at, null: false
    end
    add_index :checkout_returns, [ :organization_id, :checkout_id ]
    tenant_fk :checkout_returns, :checkouts, column: :checkout_id, on_delete: :cascade
    tenant_fk :checkout_returns, :locations, column: :location_id
    tenant_fk :checkout_returns, :stock_transactions, column: :stock_transaction_id
    add_check_constraint :checkout_returns, "outcome IN ('returned', 'lost')", name: "checkout_returns_outcome_check"
    add_check_constraint :checkout_returns, "quantity > 0", name: "checkout_returns_quantity_check"

    # Stock set aside for a job or pick list: lowers "available", not "on hand".
    create_table :reservations do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.bigint :location_id, null: false
      t.bigint :job_id
      t.bigint :pick_list_id
      t.decimal :quantity, precision: 18, scale: 4, null: false
      t.string :status, null: false, default: "active"
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      t.timestamps
    end
    add_index :reservations, [ :organization_id, :item_id, :location_id ], where: "status = 'active'", name: "index_reservations_active"
    add_index :reservations, [ :organization_id, :job_id ]
    add_index :reservations, [ :organization_id, :pick_list_id ]
    tenant_fk :reservations, :items, column: :item_id
    tenant_fk :reservations, :locations, column: :location_id
    tenant_fk :reservations, :jobs, column: :job_id
    add_check_constraint :reservations, "status IN ('active', 'released', 'fulfilled')", name: "reservations_status_check"
    add_check_constraint :reservations, "quantity > 0", name: "reservations_quantity_check"
  end
end
