# Undo (ADR-076): a check-out taken back within 30 seconds is "undone". Its stock comes back through a reversal in the
# ledger; the check-out stays, marked undone, out of the lists of what's out and what came back.
class AddUndoneToCheckoutStatuses < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :checkouts, "status IN ('out', 'partially_returned', 'returned', 'lost')", name: "checkouts_status_check"
    add_check_constraint :checkouts, "status IN ('out', 'partially_returned', 'returned', 'lost', 'undone')", name: "checkouts_status_check"
  end
end
