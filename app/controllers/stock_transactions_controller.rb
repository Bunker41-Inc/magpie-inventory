class StockTransactionsController < ApplicationController
  before_action :set_transaction, only: %i[show reverse]

  def index
    @filters = params.permit(:kind, :user_id, :location_id, :item_id, :from, :to).to_h.symbolize_keys
    scope = current_organization.stock_transactions.recent.includes(:user, stock_movements: %i[item location])
    scope = scope.where(kind: @filters[:kind]) if StockTransaction::KIND_LABELS.key?(@filters[:kind])
    scope = scope.where(user_id: @filters[:user_id]) if @filters[:user_id].present?
    scope = scope.where(id: StockMovement.where(organization: current_organization, item_id: @filters[:item_id]).select(:stock_transaction_id)) if @filters[:item_id].present?
    scope = scope.where(id: StockMovement.where(organization: current_organization, location_id: Location.subtree_of(@filters[:location_id].to_i).select(:id)).select(:stock_transaction_id)) if @filters[:location_id].present?
    scope = scope.where(occurred_at: Date.parse(@filters[:from]).beginning_of_day..) if valid_date?(@filters[:from])
    scope = scope.where(occurred_at: ..Date.parse(@filters[:to]).end_of_day) if valid_date?(@filters[:to])
    scope = restrict_to_visible_locations(scope)
    @page = Paginator.new(scope, page: params[:page])
  end

  def show
    @movements = @transaction.stock_movements.includes(:item, :location, :lot, :item_unit)
  end

  def reverse
    authorize!("stock.approve_adjustments")
    result = Inventory::Reversal.call(transaction: @transaction, actor: current_membership, note: params[:note])
    redirect_to stock_transaction_path(result.stock_transaction), notice: "Change reversed.", status: :see_other
  rescue Inventory::Ledger::Error => e
    redirect_to stock_transaction_path(@transaction), alert: e.message, status: :see_other
  end

  private

  def set_transaction
    @transaction = restrict_to_visible_locations(current_organization.stock_transactions).find(params[:id])
  end

  def restrict_to_visible_locations(scope)
    return scope unless current_membership.restricted_to_locations?
    scope.where(id: StockMovement.where(organization: current_organization, location_id: current_membership.visible_locations.select(:id)).select(:stock_transaction_id))
  end

  def valid_date?(value) = value.present? && (Date.iso8601(value) rescue false)
end
