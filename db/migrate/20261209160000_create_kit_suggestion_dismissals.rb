# "Make a kit?" (ADR-080): items often used together on the same job are offered as a kit until someone who sets up
# kits says no to them. That answer is kept for the organization, by the items' ids in order.
class CreateKitSuggestionDismissals < ActiveRecord::Migration[8.1]
  def change
    create_table :kit_suggestion_dismissals do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :item_ids, array: true, null: false
      t.references :user, foreign_key: true
      t.timestamps
    end
    add_index :kit_suggestion_dismissals, [ :organization_id, :item_ids ], unique: true
    add_check_constraint :kit_suggestion_dismissals, "cardinality(item_ids) >= 2", name: "kit_suggestion_dismissals_items_check"
  end
end
