class CreateWebhooks < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_endpoints do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :url, null: false
      t.text :secret, null: false
      t.string :events, array: true, null: false, default: []
      t.boolean :active, null: false, default: true
      t.integer :consecutive_failures, null: false, default: 0
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      t.timestamps
    end
    add_index :webhook_endpoints, [ :organization_id, :active ]

    create_table :webhook_deliveries do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :webhook_endpoint, null: false, foreign_key: { on_delete: :cascade }
      t.string :event, null: false
      t.string :event_id, null: false
      t.jsonb :payload, null: false, default: {}
      t.string :status, null: false, default: "pending"
      t.integer :attempts, null: false, default: 0
      t.integer :response_code
      t.text :last_error
      t.datetime :delivered_at
      t.timestamps
    end
    add_index :webhook_deliveries, [ :organization_id, :created_at ]
    add_check_constraint :webhook_deliveries, "status IN ('pending', 'delivered', 'failed')", name: "webhook_deliveries_status_check"
  end
end
