# Jobs are gone (ADR-064): no jobs table, no job_id anywhere. What a job used
# is now an optional free-text job reference (a work order or RO number) on
# the stock change, the approval request and the pick list. Check-outs go to a
# person; reservations are a pick list's.
#
# stock_transactions is append-only (a trigger rejects UPDATE and DELETE), so
# its job_id is dropped, not cleared first. Column DDL is allowed.
class RemoveJobs < ActiveRecord::Migration[8.1]
  def up
    # Check-outs to a job alone go to a contact named after the job, so every
    # check-out has a person.
    execute <<~SQL
      INSERT INTO people (organization_id, name, created_at, updated_at)
      SELECT DISTINCT j.organization_id, LEFT(j.name, 120), NOW(), NOW()
      FROM checkouts c JOIN jobs j ON j.organization_id = c.organization_id AND j.id = c.job_id
      WHERE c.person_id IS NULL
        AND NOT EXISTS (SELECT 1 FROM people p WHERE p.organization_id = j.organization_id AND lower(p.name) = lower(LEFT(j.name, 120)));
      UPDATE checkouts c SET person_id = (
        SELECT p.id FROM people p JOIN jobs j ON j.organization_id = c.organization_id AND j.id = c.job_id
        WHERE p.organization_id = c.organization_id AND lower(p.name) = lower(LEFT(j.name, 120)) ORDER BY p.id LIMIT 1)
      WHERE c.person_id IS NULL AND c.job_id IS NOT NULL;
    SQL
    remove_check_constraint :checkouts, name: "checkouts_assignee_check"
    remove_foreign_key :checkouts, :jobs, column: [ :organization_id, :job_id ]
    remove_column :checkouts, :job_id
    change_column_null :checkouts, :person_id, false

    execute "DELETE FROM reservations WHERE pick_list_id IS NULL"
    remove_foreign_key :reservations, :jobs, column: [ :organization_id, :job_id ]
    remove_column :reservations, :job_id
    change_column_null :reservations, :pick_list_id, false

    remove_foreign_key :pick_lists, :jobs, column: [ :organization_id, :job_id ]
    remove_column :pick_lists, :job_id
    add_column :pick_lists, :job_reference, :string, limit: 60

    remove_foreign_key :adjustment_requests, name: "fk_adjustment_requests_job"
    remove_column :adjustment_requests, :job_id
    add_column :adjustment_requests, :job_reference, :string, limit: 60

    remove_foreign_key :stock_transactions, :jobs, column: [ :organization_id, :job_id ]
    remove_column :stock_transactions, :job_id
    add_column :stock_transactions, :job_reference, :string, limit: 60
    # Whether an organization records job references at all, answered without reading its whole history.
    add_index :stock_transactions, :organization_id, where: "job_reference IS NOT NULL", name: "index_stock_transactions_with_job_reference"

    execute "DELETE FROM comments WHERE commentable_type = 'Job'" if table_exists?(:comments)
    drop_table :jobs

    execute "DELETE FROM number_sequences WHERE key = 'job'"
    execute "UPDATE roles SET permissions = array_remove(permissions, 'jobs.manage') WHERE 'jobs.manage' = ANY(permissions)"
    execute <<~SQL
      UPDATE organizations SET settings = jsonb_set(settings, '{features}', (settings->'features') - 'jobs')
      WHERE jsonb_typeof(settings->'features') = 'array' AND settings->'features' ? 'jobs'
    SQL
  end

  # Puts the structure back, empty: jobs, links and permissions aren't restored.
  def down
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
      t.string :vehicle
      t.string :vin
    end
    add_index :jobs, [ :organization_id, :id ], unique: true
    add_index :jobs, [ :organization_id, :number ], unique: true
    add_index :jobs, [ :organization_id, :status ]
    add_foreign_key :jobs, :locations, column: [ :organization_id, :location_id ], primary_key: [ :organization_id, :id ]
    add_check_constraint :jobs, "status IN ('planned', 'active', 'completed', 'cancelled')", name: "jobs_status_check"

    remove_column :stock_transactions, :job_reference
    add_column :stock_transactions, :job_id, :bigint
    add_index :stock_transactions, [ :organization_id, :job_id ], where: "job_id IS NOT NULL"
    add_foreign_key :stock_transactions, :jobs, column: [ :organization_id, :job_id ], primary_key: [ :organization_id, :id ]

    remove_column :adjustment_requests, :job_reference
    add_column :adjustment_requests, :job_id, :bigint
    execute <<~SQL
      ALTER TABLE adjustment_requests ADD CONSTRAINT fk_adjustment_requests_job
        FOREIGN KEY (organization_id, job_id) REFERENCES jobs (organization_id, id) ON DELETE SET NULL (job_id);
    SQL

    remove_column :pick_lists, :job_reference
    add_column :pick_lists, :job_id, :bigint
    add_foreign_key :pick_lists, :jobs, column: [ :organization_id, :job_id ], primary_key: [ :organization_id, :id ]

    change_column_null :reservations, :pick_list_id, true
    add_column :reservations, :job_id, :bigint
    add_index :reservations, [ :organization_id, :job_id ]
    add_foreign_key :reservations, :jobs, column: [ :organization_id, :job_id ], primary_key: [ :organization_id, :id ]

    change_column_null :checkouts, :person_id, true
    add_column :checkouts, :job_id, :bigint
    add_index :checkouts, [ :organization_id, :job_id ]
    add_foreign_key :checkouts, :jobs, column: [ :organization_id, :job_id ], primary_key: [ :organization_id, :id ]
    add_check_constraint :checkouts, "person_id IS NOT NULL OR job_id IS NOT NULL", name: "checkouts_assignee_check"
  end
end
