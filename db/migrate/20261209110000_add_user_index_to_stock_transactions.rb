# What a person did lately, read back from the ledger (ADR-075): the job reference they used last today, the places they
# used lately, where they last took an item from and where they last moved something to.
class AddUserIndexToStockTransactions < ActiveRecord::Migration[8.1]
  def change
    add_index :stock_transactions, %i[organization_id user_id created_at], name: "index_stock_transactions_by_person"
  end
end
