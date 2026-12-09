# The "which item?" search on Use, Throw out, Move, Update stock and Check out (items/_picker_results): the same
# search as the Search page (Items::Search), the best matches first, corrected spelling said so, and the nearest names
# when nothing matches.
module ItemPicking
  extend ActiveSupport::Concern

  PICKER_RESULTS = 20

  private

  def search_items_to_pick(scope = current_organization.items.active)
    return if params[:q].blank?
    @item_search = Items::Search.new(scope, params[:q], membership: current_membership)
    @query_results = @item_search.ranked.includes(:unit, photos_attachments: :blob).limit(PICKER_RESULTS).to_a
  end
end
