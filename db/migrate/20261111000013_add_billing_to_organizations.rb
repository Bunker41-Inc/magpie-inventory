class AddBillingToOrganizations < ActiveRecord::Migration[8.1]
  def change
    change_table :organizations, bulk: true do |t|
      t.string :plan_key, null: false, default: "default"
      t.string :subscription_status, null: false, default: "none"
      t.string :stripe_customer_id
      t.string :stripe_subscription_id
      t.datetime :trial_ends_at
      t.datetime :current_period_ends_at
      t.references :deletion_requested_by, foreign_key: { to_table: :users }, index: false
    end
    add_index :organizations, :stripe_customer_id, unique: true, where: "stripe_customer_id IS NOT NULL"

    create_table :processed_webhook_events do |t|
      t.string :provider, null: false
      t.string :event_id, null: false
      t.datetime :created_at, null: false
    end
    add_index :processed_webhook_events, [ :provider, :event_id ], unique: true
  end
end
