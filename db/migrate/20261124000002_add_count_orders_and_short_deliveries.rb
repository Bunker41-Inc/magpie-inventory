# From a finished count to an order: a draft purchase order remembers the
# count it was made from, and closing an order records what never arrived on
# each line (quantity_short, in packages like quantity_ordered).
class AddCountOrdersAndShortDeliveries < ActiveRecord::Migration[8.1]
  def change
    add_column :purchase_orders, :stock_count_id, :bigint
    add_index :purchase_orders, [ :organization_id, :stock_count_id ], where: "stock_count_id IS NOT NULL"
    add_foreign_key :purchase_orders, :stock_counts, column: [ :organization_id, :stock_count_id ], primary_key: [ :organization_id, :id ]

    add_column :purchase_order_lines, :quantity_short, :decimal, precision: 18, scale: 4, null: false, default: 0
    add_check_constraint :purchase_order_lines, "quantity_short >= 0", name: "po_lines_short_check"
  end
end
