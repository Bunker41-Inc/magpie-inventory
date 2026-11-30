class AddVehiclesAndPartNumbers < ActiveRecord::Migration[8.1]
  # Auto repair and parts (ADR-034): the vehicle a job is for, and the other
  # numbers a part goes by (OEM, aftermarket, superseded), found by search.
  def change
    add_column :jobs, :vehicle, :string
    add_column :jobs, :vin, :string
    add_column :items, :part_numbers, :string, array: true, null: false, default: []
    add_index :items, :part_numbers, using: :gin
  end
end
