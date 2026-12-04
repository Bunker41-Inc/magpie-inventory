# The shared demo account (ADR-046): the login everyone trying Magpie shares, with what could lock others out or
# reach real people turned off, rebuilt nightly by Demo::Account.
class AddDemoToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :demo, :boolean, null: false, default: false
  end
end
