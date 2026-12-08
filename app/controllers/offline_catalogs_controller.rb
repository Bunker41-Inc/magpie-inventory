# The items, places, categories and stock a person's device keeps to work with no connection, a page at a time and then
# what changed (Offline::Catalog, ADR-048). Read by lib/offline_store.js, in a browser and in the native apps' web views.
class OfflineCatalogsController < ApplicationController
  def show
    response.headers["Cache-Control"] = "no-store"
    render json: Offline::Catalog.call(membership: current_membership, cursor: params[:cursor])
  end
end
