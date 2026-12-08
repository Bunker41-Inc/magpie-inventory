# Till sales become a kind of import (ADR-068). Imports get a kind ("items", or "sales" for what sold or was used)
# and the file's SHA-256, so the same till file uploaded twice is recognized. The separate sales_imports table goes;
# there are no clients yet, so its rows are dropped rather than copied into imports.
class FoldSalesImportsIntoImports < ActiveRecord::Migration[8.1]
  def up
    add_column :imports, :kind, :string, null: false, default: "items"
    add_check_constraint :imports, "kind IN ('items', 'sales')", name: "imports_kind_check"
    add_column :imports, :checksum, :string
    add_index :imports, %i[organization_id checksum]
    drop_table :sales_imports
  end

  # The table as 20261126000005 and 20261127230526 made it, empty.
  def down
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
      t.string :checksum
    end
    add_index :sales_imports, %i[organization_id id], unique: true
    add_index :sales_imports, %i[organization_id created_at]
    add_index :sales_imports, %i[organization_id checksum]
    add_check_constraint :sales_imports, "status IN ('previewed', 'applied')", name: "sales_imports_status_check"
    add_foreign_key :sales_imports, :locations, column: %i[organization_id location_id], primary_key: %i[organization_id id]

    remove_index :imports, %i[organization_id checksum]
    remove_column :imports, :checksum
    remove_check_constraint :imports, name: "imports_kind_check"
    remove_column :imports, :kind
  end
end
