class CreateImports < ActiveRecord::Migration[8.1]
  def change
    create_table :imports do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: true, index: false
      t.string :status, null: false, default: "uploaded"
      t.string :source, null: false, default: "generic"
      t.string :filename
      t.jsonb :headers, null: false, default: []
      t.jsonb :mapping, null: false, default: {}
      t.jsonb :options, null: false, default: {}
      t.jsonb :totals, null: false, default: {}
      t.integer :row_count, null: false, default: 0
      t.integer :valid_count, null: false, default: 0
      t.integer :error_count, null: false, default: 0
      t.integer :created_count, null: false, default: 0
      t.integer :updated_count, null: false, default: 0
      t.integer :processed_count, null: false, default: 0
      t.text :failure
      t.datetime :started_at
      t.datetime :completed_at
      t.timestamps
    end
    add_index :imports, [ :organization_id, :created_at ]
    add_check_constraint :imports, "status IN ('uploaded', 'validated', 'importing', 'completed', 'failed')", name: "imports_status_check"

    create_table :import_rows do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :import, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :row_number, null: false
      t.jsonb :data, null: false, default: []
      t.jsonb :parsed, null: false, default: {}
      t.string :status, null: false, default: "pending"
      t.string :action
      t.jsonb :row_errors, null: false, default: []
      t.bigint :item_id
      t.timestamps
    end
    add_index :import_rows, [ :import_id, :row_number ], unique: true
    add_index :import_rows, [ :import_id, :status ]
    add_check_constraint :import_rows, "status IN ('pending', 'valid', 'invalid', 'imported', 'skipped', 'failed')", name: "import_rows_status_check"
  end
end
