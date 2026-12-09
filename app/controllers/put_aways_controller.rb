# Putting a delivery away (Purchasing::PutAway): one line, or all of them, moved from where they were received to their
# usual places, from the card on the order's page. Each comes back to the order, with Undo in the toast (ADR-076).
class PutAwaysController < ApplicationController
  requires_feature :purchasing
  before_action -> { authorize!("stock.move") }

  def create
    po = current_organization.purchase_orders.find(params[:purchase_order_id])
    put_away = Purchasing::PutAway.new(po:, membership: current_membership)
    ids = [ params[:line] ] if params[:line].present?
    to = params[:to].respond_to?(:to_unsafe_h) ? params[:to].to_unsafe_h : {}
    results = put_away.move!(ids:, to:, idempotency_key: idempotency_key_param("put-away"))
    offer_undo(results)
    redirect_to purchase_order_path(po), notice: message(results), status: :see_other
  rescue Inventory::Ledger::Error, Authorization::NotAuthorized => e
    redirect_to purchase_order_path(po), alert: e.message, status: :see_other
  end

  private

  # "Put away 2 ea of Brake cooling pump on Aisle 12 › Shelf B." or "Put away 4 lines from Receiving."
  def message(results)
    moved = results.flat_map(&:movements).select { |m| m.quantity_delta.positive? }
    lines = moved.group_by { |m| [ m.item_id, m.lot_id ] }
    from = results.flat_map(&:movements).find { |m| m.quantity_delta.negative? }&.location
    return "Put away #{helpers.pluralize(lines.size, 'line')} from #{helpers.location_short_label(from)}." unless lines.one?
    moves = lines.values.first
    item = moves.first.item
    "Put away #{helpers.qty(moves.sum(&:quantity_delta), item)} of #{item.name} on #{helpers.location_short_label(moves.first.location)}."
  end
end
