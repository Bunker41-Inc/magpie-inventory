class CreateApiSyncSupport < ActiveRecord::Migration[8.1]
  def change
    change_table :api_tokens, bulk: true do |t|
      t.string :device_name
      t.string :platform
      t.string :app_version
      t.string :device_id
    end
    add_index :api_tokens, [ :organization_id, :device_id ], where: "device_id IS NOT NULL"

    # Every mutation submitted by an offline client, keyed by its client
    # operation id. Replays return the stored result instead of re-applying.
    create_table :offline_mutations do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: true, index: false
      t.bigint :api_token_id
      t.string :client_operation_id, null: false
      t.string :operation_type, null: false
      t.jsonb :payload, null: false, default: {}
      t.string :status, null: false
      t.jsonb :result, null: false, default: {}
      t.datetime :client_recorded_at
      t.timestamps
    end
    add_index :offline_mutations, [ :organization_id, :client_operation_id ], unique: true, name: "index_offline_mutations_idempotency"
    add_index :offline_mutations, [ :organization_id, :user_id, :created_at ]
    add_foreign_key :offline_mutations, :api_tokens, on_delete: :nullify
    add_check_constraint :offline_mutations, "status IN ('applied', 'conflict', 'rejected')", name: "offline_mutations_status_check"

    # Deletions/archivals that offline clients must learn about.
    create_table :sync_tombstones do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :record_type, null: false
      t.bigint :record_id, null: false
      t.datetime :created_at, null: false
    end
    add_index :sync_tombstones, [ :organization_id, :created_at ]
  end
end
