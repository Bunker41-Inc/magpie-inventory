class ReorderSuggestionsController < ApplicationController
  requires_feature :purchasing
  before_action -> { authorize!("purchasing.manage") }
  before_action :load_suggestions

  # A big storeroom can have thousands of suggestions: most urgent first, a page at a time, with each vendor's
  # subtotal and the total for every page at the top (ADR-074).
  def index
    @vendor_counts = @suggestions.filter_map(&:vendor).tally.sort_by { |vendor, _| vendor.name }
    @page = Paginator.new(@list, page: params[:page], per: 100)
    costs = @list.map(&:cost)
    @by_vendor = @list.each_with_index.group_by { |s, _| s.vendor }
                      .map { |vendor, rows| [ vendor, rows.size, rows.sum { |_, i| costs[i] || 0 } ] }
                      .sort_by { |vendor, _, _| [ vendor ? 0 : 1, vendor&.name.to_s.downcase ] }
    @total = costs.sum { |cost| cost || 0 }
    @without_cost = costs.count(&:nil?)
    # Low items already on order aren't suggested: say how many, as Home does.
    @on_order = @reorder.covered_count unless @vendor_id
  end

  # The ticked rows on a page, or with all=1 every row with a vendor (in the vendor shown), however many pages: one
  # draft per vendor and delivery place.
  def create
    keys = if params[:all] == "1" then @list.select(&:vendor).map(&:key)
    elsif params[:keys] then Array(params[:keys])
    end
    pos = @reorder.create_drafts!(actor: current_membership, keys:, item_ids: Array(params[:item_ids]))
    if pos.empty?
      redirect_to reorder_suggestions_path(moves: params[:moves].presence, vendor_id: @vendor_id), alert: "Choose items that have a vendor.", status: :see_other
    else
      lines = pos.sum { |po| po.lines.size }
      redirect_to(pos.one? ? purchase_order_path(pos.first) : purchase_orders_path(status: "draft"),
                  notice: "#{pos.size} draft #{'order'.pluralize(pos.size)} created, with #{helpers.pluralize(lines, 'line')}.", status: :see_other)
    end
  end

  private

  # ?moves=off buys everything instead of moving spare stock first (ADR-027).
  def load_suggestions
    @use_moves = params[:moves] != "off"
    @reorder = Purchasing::ReorderSuggestions.new(current_organization, membership: current_membership, moves: @use_moves)
    @suggestions = @reorder.call
    @moves = @reorder.moves
    @vendor_id = params[:vendor_id].presence
    @list = @vendor_id ? @suggestions.select { |s| s.vendor&.id.to_s == @vendor_id } : @suggestions
  end
end
