# "Email to vendor" (ADR-074): when an order was emailed, and to which address on the vendor's record.
class AddEmailedToPurchaseOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :purchase_orders, :emailed_at, :datetime
    add_column :purchase_orders, :emailed_to, :string
  end
end
