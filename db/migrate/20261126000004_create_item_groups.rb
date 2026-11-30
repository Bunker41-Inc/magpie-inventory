class CreateItemGroups < ActiveRecord::Migration[8.1]
  def tenant_fk(from, to, column:, on_delete: nil)
    add_foreign_key from, to, column: [ :organization_id, column ], primary_key: [ :organization_id, :id ], on_delete:
  end

  # Sizes and colours (ADR-034): a product whose variants are each an ordinary
  # item (own SKU, barcode, stock, minimums, counts), grouped with the values
  # that set them apart ({"Size" => "M", "Colour" => "Black"}).
  def change
    create_table :item_groups do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.string :option_names, array: true, null: false, default: []
      t.timestamps
    end
    add_index :item_groups, [ :organization_id, :id ], unique: true
    add_index :item_groups, "organization_id, lower((name)::text)", unique: true, name: "index_item_groups_on_org_and_lower_name"

    add_column :items, :item_group_id, :bigint
    add_column :items, :variant_options, :jsonb, null: false, default: {}
    add_index :items, [ :organization_id, :item_group_id ], where: "item_group_id IS NOT NULL"
    tenant_fk :items, :item_groups, column: :item_group_id
  end
end
