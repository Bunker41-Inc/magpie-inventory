class CreateAlertsAndNotifications < ActiveRecord::Migration[8.1]
  def change
    # Conditions that need attention at the organization level. At most one
    # open alert per dedupe_key, so the same problem never alerts twice.
    create_table :alerts do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.string :dedupe_key, null: false
      t.string :subject_type
      t.bigint :subject_id
      t.string :status, null: false, default: "open"
      t.string :severity, null: false, default: "warning"
      t.string :title, null: false
      t.string :body
      t.string :url_path
      t.jsonb :data, null: false, default: {}
      t.datetime :triggered_at, null: false
      t.datetime :resolved_at
      t.references :dismissed_by, foreign_key: { to_table: :users }, index: false
      t.timestamps
    end
    add_index :alerts, [ :organization_id, :dedupe_key ], unique: true, where: "status = 'open'", name: "index_alerts_open_dedupe"
    add_index :alerts, [ :organization_id, :status, :triggered_at ]
    add_check_constraint :alerts, "status IN ('open', 'resolved', 'dismissed')", name: "alerts_status_check"
    add_check_constraint :alerts, "severity IN ('info', 'warning', 'critical')", name: "alerts_severity_check"

    create_table :notifications do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :alert, foreign_key: { on_delete: :nullify }, index: false
      t.string :kind, null: false
      t.string :title, null: false
      t.string :body
      t.string :url_path
      t.datetime :read_at
      t.datetime :emailed_at
      t.datetime :pushed_at
      t.datetime :created_at, null: false
    end
    add_index :notifications, [ :user_id, :organization_id, :read_at ]
    add_index :notifications, [ :user_id, :created_at ]
    add_index :notifications, [ :organization_id, :alert_id, :user_id ], unique: true, where: "alert_id IS NOT NULL", name: "index_notifications_once_per_alert"

    create_table :push_devices do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :platform, null: false
      t.string :token, null: false
      t.datetime :last_seen_at
      t.timestamps
    end
    add_index :push_devices, :token, unique: true
    add_index :push_devices, [ :user_id, :organization_id ]
  end
end
