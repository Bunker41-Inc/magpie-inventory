class CreateReportsAndExports < ActiveRecord::Migration[8.1]
  def change
    create_table :saved_reports do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :report_key, null: false
      t.string :name, null: false
      t.jsonb :filters, null: false, default: {}
      t.boolean :shared, null: false, default: false
      t.timestamps
    end
    add_index :saved_reports, [ :organization_id, :user_id ]

    create_table :exports do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.string :format, null: false
      t.jsonb :filters, null: false, default: {}
      t.string :status, null: false, default: "queued"
      t.integer :row_count
      t.text :error
      t.datetime :completed_at
      t.datetime :expires_at
      t.timestamps
    end
    add_index :exports, [ :organization_id, :user_id, :created_at ]
    add_check_constraint :exports, "status IN ('queued', 'processing', 'completed', 'failed')", name: "exports_status_check"
    add_check_constraint :exports, "format IN ('csv', 'xlsx', 'pdf')", name: "exports_format_check"
  end
end
