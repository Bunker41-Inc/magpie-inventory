# Lot-tracked items can be checked out: the check-out remembers which lot left,
# and returns go back to that lot.
class AddLotToCheckouts < ActiveRecord::Migration[8.1]
  def change
    add_reference :checkouts, :lot, foreign_key: true, index: true
  end
end
