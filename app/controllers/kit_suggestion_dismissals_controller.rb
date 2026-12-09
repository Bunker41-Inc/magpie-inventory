# "Not a kit" on a "Make a kit?" suggestion (Kits::Suggestions, ADR-080): kept for the organization, so those items
# aren't offered as a kit again, on the Kits page or after using one of them.
class KitSuggestionDismissalsController < ApplicationController
  before_action -> { authorize!("items.manage") }

  def create
    ids = Kits::Suggestions.parse_key(params[:items])
    ids &= current_organization.items.where(id: ids).pluck(:id)
    if ids.size >= 2
      current_organization.kit_suggestion_dismissals.create_with(user: current_user).find_or_create_by!(item_ids: ids)
    end
    redirect_to (params[:return_to] == "use" ? usage_path : kits_path), notice: "Those won't be offered as a kit again.", status: :see_other
  end
end
