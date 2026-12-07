# Every site at once (ADR-027): stock at each site side by side, what's low
# where, and what can be moved between sites before buying more.
class SitesController < ApplicationController
  def index
    within = current_membership.visible_locations.active.find(params[:within]) if params[:within].present?
    @overview = Locations::Overview.new(current_organization, membership: current_membership, within:)
    return redirect_to(location_path(within)) if within && @overview.sites.empty?
    @filters = params.permit(:q, :category_id, :state).to_h.symbolize_keys
    @page = Paginator.new(@overview.items(@filters), page: params[:page], per: 50)
    @cells = @overview.cells(@page.records)
    @categories = current_organization.categories.order(:name)
    @show_cost = can?("stock.view_cost")
    # The same low and out totals as Home, so the two pages never disagree (ADR-025).
    @health = Items::Health.new(current_organization, membership: current_membership) unless within
    @moves = Purchasing::ReorderSuggestions.new(current_organization, membership: current_membership).moves.select { |move| @overview.site_of.key?(move.to.id) }
  end
end
