# From a finished count to an order (ADR-028): what the count covered that's
# at or below a minimum, by vendor, made into draft purchase orders that
# remember the count.
class StockCountOrdersController < ApplicationController
  requires_feature :purchasing
  before_action -> { authorize!("purchasing.manage") }
  before_action :load_plan

  def show
    @orders = @count.purchase_orders.includes(:vendor).order(:id)
  end

  def create
    pos = @plan.create_drafts!(actor: current_membership, keys: params[:keys])
    if pos.empty?
      redirect_to stock_count_order_path(@count, moves: params[:moves].presence), alert: "Choose items that have a vendor.", status: :see_other
    elsif pos.one?
      redirect_to purchase_order_path(pos.first), notice: "Draft order created from #{@count.reference}.", status: :see_other
    else
      redirect_to stock_count_order_path(@count), notice: "#{pos.size} draft orders created, one for each vendor.", status: :see_other
    end
  end

  private

  def load_plan
    @count = current_organization.stock_counts.find(params[:stock_count_id])
    return redirect_to(review_stock_count_path(@count), alert: "Complete the count first: stock changes when it's completed.") unless @count.completed?
    @use_moves = params[:moves] != "off"
    @plan = Counts::OrderPlan.new(@count, membership: current_membership, moves: @use_moves)
  end
end
