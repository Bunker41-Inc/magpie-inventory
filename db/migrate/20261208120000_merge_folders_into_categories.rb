# One nested grouping for items, called categories (ADR-066). The flat
# categories table and items.category_id go first, then folders become
# categories and items.folder_id becomes category_id, with their indexes,
# sequence and foreign keys. Saved choices that named folders (count scopes,
# saved and queued report filters) are carried over; the old flat category
# choices are dropped. Rolling back restores the structure (an empty flat
# categories table).
class MergeFoldersIntoCategories < ActiveRecord::Migration[8.1]
  SCOPES = { stock_counts: :scope, count_templates: :scope }.freeze
  FILTERS = { saved_reports: :filters, exports: :filters }.freeze

  def up
    SCOPES.each { |table, column| rename_json_key(table, column, from: "folder_ids", to: "category_ids") }
    FILTERS.each { |table, column| rename_json_key(table, column, from: "folder_id", to: "category_id") }
    execute "UPDATE import_rows SET action = 'place' WHERE action = 'folder'"

    remove_foreign_key :items, :categories, column: [ :organization_id, :category_id ]
    remove_index :items, [ :organization_id, :category_id ]
    remove_column :items, :category_id
    drop_table :categories

    remove_foreign_key :items, :folders, column: [ :organization_id, :folder_id ]
    remove_foreign_key :folders, :folders, column: [ :organization_id, :parent_id ]
    remove_foreign_key :folders, :organizations
    rename_table :folders, :categories
    rename_constraints :categories, from: "folders_", to: "categories_"
    rename_index :categories, "index_folders_on_org_parent_lower_name", "index_categories_on_org_parent_lower_name"
    rename_column :items, :folder_id, :category_id
    add_foreign_key :categories, :organizations, on_delete: :cascade
    tenant_fk :categories, :categories, column: :parent_id
    tenant_fk :items, :categories, column: :category_id

    rename_record_type(from: "Folder", to: "Category")
  end

  def down
    rename_record_type(from: "Category", to: "Folder")

    remove_foreign_key :items, :categories, column: [ :organization_id, :category_id ]
    remove_foreign_key :categories, :categories, column: [ :organization_id, :parent_id ]
    remove_foreign_key :categories, :organizations
    rename_column :items, :category_id, :folder_id
    rename_index :categories, "index_categories_on_org_parent_lower_name", "index_folders_on_org_parent_lower_name"
    rename_table :categories, :folders
    rename_constraints :folders, from: "categories_", to: "folders_"
    add_foreign_key :folders, :organizations, on_delete: :cascade
    tenant_fk :folders, :folders, column: :parent_id
    tenant_fk :items, :folders, column: :folder_id

    create_table :categories do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.string :color
      t.timestamps
    end
    add_index :categories, [ :organization_id, :id ], unique: true
    add_index :categories, "organization_id, lower(name)", unique: true, name: "index_categories_on_org_lower_name"
    add_column :items, :category_id, :bigint
    add_index :items, [ :organization_id, :category_id ]
    tenant_fk :items, :categories, column: :category_id

    execute "UPDATE import_rows SET action = 'folder' WHERE action = 'place'"
    SCOPES.each { |table, column| rename_json_key(table, column, from: "category_ids", to: "folder_ids") }
    FILTERS.each { |table, column| rename_json_key(table, column, from: "category_id", to: "folder_id") }
  end

  private

  def tenant_fk(from, to, column:)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ]
  end

  # PostgreSQL 18 names NOT NULL constraints after the table (folders_name_not_null); renaming the table keeps them.
  # Older versions have none of these, so only the ones there are renamed.
  def rename_constraints(table, from:, to:)
    names = select_values("SELECT conname FROM pg_constraint WHERE conrelid = #{quote(table.to_s)}::regclass AND contype = 'n'")
    names.select { |name| name.start_with?(from) }.each do |name|
      execute "ALTER TABLE #{quote_table_name(table)} RENAME CONSTRAINT #{quote_column_name(name)} TO #{quote_column_name(name.sub(from, to))}"
    end
  end

  # The `to` key held the old flat categories: it goes, and `from` takes its name.
  def rename_json_key(table, column, from:, to:)
    execute "UPDATE #{table} SET #{column} = #{column} - '#{to}' WHERE #{column} ? '#{to}'"
    execute <<~SQL
      UPDATE #{table} SET #{column} = (#{column} - '#{from}') || jsonb_build_object('#{to}', #{column} -> '#{from}')
      WHERE #{column} ? '#{from}'
    SQL
  end

  # Records that point at a folder by class name. The old flat categories had
  # no audit events or tombstones, so nothing else says "Category" yet. Audit
  # events are append-only (a trigger), so it's lifted for this one rename.
  def rename_record_type(from:, to:)
    execute "UPDATE sync_tombstones SET record_type = '#{to}' WHERE record_type = '#{from}'"
    execute "ALTER TABLE audit_events DISABLE TRIGGER audit_events_append_only"
    execute "UPDATE audit_events SET auditable_type = '#{to}' WHERE auditable_type = '#{from}'"
    execute "UPDATE audit_events SET action = '#{to.downcase}.created' WHERE action = '#{from.downcase}.created'"
    execute "ALTER TABLE audit_events ENABLE TRIGGER audit_events_append_only"
  end
end
