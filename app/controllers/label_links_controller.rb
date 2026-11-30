# /s/:code — the URL encoded in printed QR labels. Phones' camera apps open it
# directly. The code is resolved only within organizations the signed-in user
# belongs to; anything else is a plain 404.
class LabelLinksController < ApplicationController
  def show
    code = PublicCode.normalize(params[:code])
    org_ids = current_user.memberships.active.select(:organization_id)
    if (item = Item.active.where(organization_id: org_ids).find_by(code:))
      redirect_to item_path(item, **organization_url_options(item.organization))
    elsif (location = Location.active.where(organization_id: org_ids).find_by(code:))
      membership = current_user.membership_for(location.organization)
      raise ActiveRecord::RecordNotFound unless membership.location_permitted?(location)
      redirect_to location_path(location, **organization_url_options(location.organization))
    else
      raise ActiveRecord::RecordNotFound
    end
  end
end
