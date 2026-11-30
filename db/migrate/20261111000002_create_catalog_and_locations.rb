class CreateCatalogAndLocations < ActiveRecord::Migration[8.1]
  # Helper: tenant-safe composite foreign key (organization_id, <col>) → parent(organization_id, id).
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete: on_delete
  end

  def change
    create_table :locations do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :parent_id
      t.bigint :ancestor_ids, array: true, null: false, default: []
      t.string :name, null: false
      t.string :kind, null: false, default: "area"
      t.string :code, null: false
      t.text :description
      t.text :address
      t.integer :position, null: false, default: 0
      t.datetime :archived_at
      t.timestamps
    end
    add_index :locations, [ :organization_id, :id ], unique: true
    add_index :locations, :code, unique: true
    add_index :locations, "organization_id, parent_id, lower(name)", unique: true, nulls_not_distinct: true,
              name: "index_locations_on_org_parent_lower_name"
    add_index :locations, :ancestor_ids, using: :gin
    tenant_fk :locations, :locations, column: :parent_id
    add_check_constraint :locations,
      "kind IN ('warehouse', 'store', 'building', 'room', 'area', 'aisle', 'shelf', 'bin', 'vehicle', 'job_site', 'other')",
      name: "locations_kind_check"

    create_table :membership_locations do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :membership_id, null: false
      t.bigint :location_id, null: false
      t.timestamps
    end
    add_index :membership_locations, [ :membership_id, :location_id ], unique: true
    tenant_fk :membership_locations, :memberships, column: :membership_id, on_delete: :cascade
    tenant_fk :membership_locations, :locations, column: :location_id, on_delete: :cascade

    create_table :folders do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :parent_id
      t.bigint :ancestor_ids, array: true, null: false, default: []
      t.string :name, null: false
      t.string :color
      t.integer :position, null: false, default: 0
      t.datetime :archived_at
      t.timestamps
    end
    add_index :folders, [ :organization_id, :id ], unique: true
    add_index :folders, "organization_id, parent_id, lower(name)", unique: true, nulls_not_distinct: true,
              name: "index_folders_on_org_parent_lower_name"
    add_index :folders, :ancestor_ids, using: :gin
    tenant_fk :folders, :folders, column: :parent_id

    create_table :categories do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.string :color
      t.timestamps
    end
    add_index :categories, [ :organization_id, :id ], unique: true
    add_index :categories, "organization_id, lower(name)", unique: true, name: "index_categories_on_org_lower_name"

    create_table :units do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.string :abbreviation, null: false
      t.integer :decimal_places, null: false, default: 0
      t.timestamps
    end
    add_index :units, [ :organization_id, :id ], unique: true
    add_index :units, "organization_id, lower(name)", unique: true, name: "index_units_on_org_lower_name"
    add_check_constraint :units, "decimal_places BETWEEN 0 AND 4", name: "units_decimal_places_check"

    create_table :vendors do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.string :contact_name
      t.string :email
      t.string :phone
      t.string :website
      t.text :address
      t.string :account_number
      t.integer :lead_time_days
      t.text :notes
      t.datetime :archived_at
      t.timestamps
    end
    add_index :vendors, [ :organization_id, :id ], unique: true
    add_index :vendors, "organization_id, lower(name)", unique: true, name: "index_vendors_on_org_lower_name"

    create_table :custom_field_definitions do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.string :field_type, null: false, default: "text"
      t.string :options, array: true, null: false, default: []
      t.boolean :required, null: false, default: false
      t.integer :position, null: false, default: 0
      t.datetime :archived_at
      t.timestamps
    end
    add_index :custom_field_definitions, [ :organization_id, :id ], unique: true
    add_index :custom_field_definitions, "organization_id, lower(name)", unique: true,
              name: "index_custom_fields_on_org_lower_name"
    add_check_constraint :custom_field_definitions,
      "field_type IN ('text', 'long_text', 'number', 'date', 'checkbox', 'dropdown', 'url', 'phone', 'email')",
      name: "custom_field_definitions_type_check"

    create_table :items do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :folder_id
      t.bigint :category_id
      t.bigint :unit_id
      t.bigint :vendor_id
      t.integer :number, null: false
      t.string :code, null: false
      t.string :name, null: false
      t.text :description
      t.string :sku
      t.string :vendor_sku
      t.string :item_type, null: false, default: "consumable"
      t.boolean :serialized, null: false, default: false
      t.boolean :track_lots, null: false, default: false
      t.boolean :track_expiry, null: false, default: false
      t.decimal :cost, precision: 15, scale: 4
      t.decimal :price, precision: 15, scale: 4
      t.decimal :min_quantity, precision: 18, scale: 4
      t.decimal :reorder_quantity, precision: 18, scale: 4
      t.decimal :quantity_on_hand, precision: 18, scale: 4, null: false, default: 0
      t.jsonb :custom_fields, null: false, default: {}
      t.text :notes
      t.datetime :archived_at
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamps
      t.virtual :search_vector, type: :tsvector, stored: true, as: <<~SQL.squish
        setweight(to_tsvector('simple', coalesce(name, '')), 'A') ||
        setweight(to_tsvector('simple', coalesce(sku, '')), 'A') ||
        setweight(to_tsvector('simple', coalesce(description, '')), 'C') ||
        setweight(to_tsvector('simple', coalesce(notes, '')), 'D')
      SQL
    end
    add_index :items, [ :organization_id, :id ], unique: true
    add_index :items, [ :organization_id, :number ], unique: true
    add_index :items, :code, unique: true
    add_index :items, "organization_id, lower(sku)", unique: true, where: "sku IS NOT NULL AND sku <> ''",
              name: "index_items_on_org_lower_sku"
    add_index :items, [ :organization_id, :folder_id ]
    add_index :items, [ :organization_id, :category_id ]
    add_index :items, [ :organization_id, :vendor_id ]
    add_index :items, [ :organization_id, :updated_at ]
    add_index :items, :search_vector, using: :gin
    add_index :items, :name, using: :gin, opclass: :gin_trgm_ops, name: "index_items_on_name_trgm"
    add_index :items, :custom_fields, using: :gin
    tenant_fk :items, :folders, column: :folder_id
    tenant_fk :items, :categories, column: :category_id
    tenant_fk :items, :units, column: :unit_id
    tenant_fk :items, :vendors, column: :vendor_id
    add_check_constraint :items, "item_type IN ('consumable', 'equipment')", name: "items_item_type_check"
    add_check_constraint :items, "cost IS NULL OR cost >= 0", name: "items_cost_check"
    add_check_constraint :items, "price IS NULL OR price >= 0", name: "items_price_check"
    add_check_constraint :items, "min_quantity IS NULL OR min_quantity >= 0", name: "items_min_quantity_check"
    add_check_constraint :items, "reorder_quantity IS NULL OR reorder_quantity > 0", name: "items_reorder_quantity_check"
    add_check_constraint :items, "NOT (serialized AND track_lots)", name: "items_serialized_or_lots_check"

    create_table :tags do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :tags, [ :organization_id, :id ], unique: true
    add_index :tags, "organization_id, lower(name)", unique: true, name: "index_tags_on_org_lower_name"

    create_table :item_tags do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.bigint :tag_id, null: false
      t.timestamps
    end
    add_index :item_tags, [ :item_id, :tag_id ], unique: true
    add_index :item_tags, [ :organization_id, :tag_id ]
    tenant_fk :item_tags, :items, column: :item_id, on_delete: :cascade
    tenant_fk :item_tags, :tags, column: :tag_id, on_delete: :cascade

    create_table :item_barcodes do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.string :value, null: false
      t.string :lookup_value, null: false
      t.string :symbology
      t.timestamps
    end
    add_index :item_barcodes, [ :organization_id, :lookup_value ], unique: true
    add_index :item_barcodes, [ :organization_id, :item_id ]
    tenant_fk :item_barcodes, :items, column: :item_id, on_delete: :cascade

    create_table :lots do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.string :number, null: false
      t.date :expires_on
      t.text :notes
      t.timestamps
    end
    add_index :lots, [ :organization_id, :id ], unique: true
    add_index :lots, "organization_id, item_id, lower(number)", unique: true, name: "index_lots_on_org_item_lower_number"
    add_index :lots, [ :organization_id, :expires_on ]
    tenant_fk :lots, :items, column: :item_id

    create_table :item_units do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.bigint :location_id
      t.string :serial_number, null: false
      t.string :status, null: false, default: "in_stock"
      t.string :condition
      t.date :acquired_on
      t.date :warranty_expires_on
      t.date :maintenance_due_on
      t.integer :maintenance_interval_days
      t.text :notes
      t.timestamps
    end
    add_index :item_units, [ :organization_id, :id ], unique: true
    add_index :item_units, "organization_id, item_id, lower(serial_number)", unique: true,
              name: "index_item_units_on_org_item_lower_serial"
    add_index :item_units, "organization_id, lower(serial_number)", name: "index_item_units_on_org_lower_serial"
    add_index :item_units, [ :organization_id, :location_id ]
    add_index :item_units, [ :organization_id, :maintenance_due_on ], where: "maintenance_due_on IS NOT NULL"
    tenant_fk :item_units, :items, column: :item_id
    tenant_fk :item_units, :locations, column: :location_id
    add_check_constraint :item_units, "status IN ('in_stock', 'checked_out', 'retired', 'lost')", name: "item_units_status_check"
    add_check_constraint :item_units, "(status = 'in_stock') = (location_id IS NOT NULL)", name: "item_units_location_check"

    create_table :favorites do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.timestamps
    end
    add_index :favorites, [ :organization_id, :user_id, :item_id ], unique: true
    tenant_fk :favorites, :items, column: :item_id, on_delete: :cascade

    create_table :recent_views do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_id, null: false
      t.datetime :viewed_at, null: false
    end
    add_index :recent_views, [ :organization_id, :user_id, :item_id ], unique: true
    add_index :recent_views, [ :organization_id, :user_id, :viewed_at ]
    tenant_fk :recent_views, :items, column: :item_id, on_delete: :cascade
  end
end
