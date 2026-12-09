# Makes the chosen "move before you buy" moves (Inventory::Rebalance). The
# plan is worked out again here, so only moves that are still needed are
# made, and submitting twice moves nothing the second time.
class SuggestedTransfersController < ApplicationController
  before_action -> { authorize!("stock.move") }

  def create
    keys = Array(params[:moves]).map(&:to_s)
    moves = Purchasing::ReorderSuggestions.new(current_organization, membership: current_membership).moves
                                          .select { |move| keys.include?(move.key) && !move.serialized? }
    @errors = []
    made, failed = moves.partition { |move| transfer(move) }
    flash[:notice] = "Made #{helpers.pluralize(made.size, 'move')}." if made.any?
    if failed.any?
      flash[:alert] = "Couldn't move #{failed.map { |m| m.item.name }.uniq.to_sentence}: #{@errors.uniq.to_sentence}"
    elsif made.empty?
      flash[:alert] = "Nothing was moved. Stock has changed since the list was made; check it again."
    end
    redirect_to return_path, status: :see_other
  end

  private

  def transfer(move)
    transfer = Inventory::Transfer.new(organization: current_organization, actor: current_membership, item: move.item, from_location: move.from,
                                       to_location: move.to, lot: move.lot, quantity: move.quantity.to_s,
                                       note: "Moved to cover the minimum at #{move.to.name}", idempotency_key: "#{idempotency_key_param('suggested_transfer')}:#{move.key}")
    transfer.save.tap { |ok| @errors.concat(transfer.errors.full_messages) unless ok }
  end

  def return_path
    case params[:return_to]
    when "reorder" then reorder_suggestions_path
    when "attention" then notifications_path(tab: "attention")
    when /\Acount-(\d+)\z/ then stock_count_order_path(current_organization.stock_counts.find(Regexp.last_match(1)))
    else sites_path
    end
  end
end
