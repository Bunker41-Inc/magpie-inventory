class ReorderSuggestionsController < ApplicationController
  requires_feature :purchasing
  before_action -> { authorize!("purchasing.manage") }
  before_action :load_suggestions

  # A big storeroom can have thousands of suggestions: by vendor, a page at a time.
  def index
    @vendor_counts = @suggestions.filter_map(&:vendor).tally.sort_by { |vendor, _| vendor.name }
    @vendor_id = params[:vendor_id].presence
    list = @vendor_id ? @suggestions.select { |s| s.vendor&.id.to_s == @vendor_id } : @suggestions
    @page = Paginator.new(list, page: params[:page], per: 100)
  end

  def create
    pos = @reorder.create_drafts!(actor: current_membership, keys: params[:keys] ? Array(params[:keys]) : nil, item_ids: Array(params[:item_ids]))
    if pos.empty?
      redirect_to reorder_suggestions_path(moves: params[:moves].presence), alert: "Choose items that have a vendor.", status: :see_other
    else
      redirect_to(pos.one? ? purchase_order_path(pos.first) : purchase_orders_path, notice: "#{pos.size} draft #{'order'.pluralize(pos.size)} created.", status: :see_other)
    end
  end

  private

  # ?moves=off buys everything instead of moving spare stock first (ADR-027).
  def load_suggestions
    @use_moves = params[:moves] != "off"
    @reorder = Purchasing::ReorderSuggestions.new(current_organization, membership: current_membership, moves: @use_moves)
    @suggestions = @reorder.call
    @moves = @reorder.moves
  end
end
