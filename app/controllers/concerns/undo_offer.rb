# Undo (ADR-076): a save that changed stock names what it made in the flash, and the toast (shared/_flash) offers Undo
# for 30 seconds. One line after a save that worked, before its redirect: `offer_undo(@adjustment)`. Takes
# Inventory::Adjustment (a change posted, or a request waiting for approval), Inventory::Transfer, Checkouts::CheckOut,
# an Inventory::Ledger::Result (a put-away), or several (a kit). A replayed save (the same form sent twice) offers
# nothing: the change it found may be older.
module UndoOffer
  extend ActiveSupport::Concern

  private

  def offer_undo(*changes)
    transactions, requests, checkouts, items = [], [], [], []
    changes.flatten.compact.each do |change|
      case change
      when Inventory::Adjustment
        next if change.request_replayed || change.result&.replayed?
        change.pending_approval? ? requests << change.request : transactions << change.result&.stock_transaction
      when Inventory::Transfer
        next if change.result.nil? || change.result.replayed?
        transactions << change.result.stock_transaction
      when Checkouts::CheckOut
        next unless change.checkout&.checked_out_by_id == current_user.id
        checkouts << change.checkout
        transactions << change.checkout.checkout_transaction
      when Inventory::Ledger::Result
        next if change.noop? || change.replayed?
        transactions << change.stock_transaction
        items.concat(change.movements.map(&:item_id))
        next
      end
      items << change.item&.id
    end
    token = Inventory::Undo.token(user: current_user, organization: current_organization, transactions:, requests:, checkouts:)
    flash[:undo] = { "token" => token, "items" => items.compact.uniq } if token
  end
end
