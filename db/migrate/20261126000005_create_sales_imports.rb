class CreateSalesImports < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete:
  end

  # What a till system sold, from its export (ADR-034): matched to items and
  # places, previewed, then taken off stock as "Used or sold" (returns go back).
  def change
    create_table :sales_imports do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, foreign_key: true
      t.bigint :location_id
      t.string :filename, null: false
      t.string :status, null: false, default: "previewed"
      t.jsonb :lines, null: false, default: []
      t.jsonb :unmatched, null: false, default: []
      t.jsonb :results, null: false, default: {}
      t.datetime :applied_at
      t.timestamps
    end
    add_index :sales_imports, [ :organization_id, :id ], unique: true
    add_index :sales_imports, [ :organization_id, :created_at ]
    add_check_constraint :sales_imports, "status IN ('previewed', 'applied')", name: "sales_imports_status_check"
    tenant_fk :sales_imports, :locations, column: :location_id
  end
end
