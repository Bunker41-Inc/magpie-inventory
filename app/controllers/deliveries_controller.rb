# Delivery arrived (crew screens, ADR-033): the purchase orders on their way
# to this person's places, each checked in on the usual receiving screen, and
# for anything that came without an order, Update stock with "Received". What
# came in today is listed below.
class DeliveriesController < ApplicationController
  TODAY_LIMIT = 30

  def show
    raise Authorization::NotAuthorized unless helpers.crew_deliveries?
    location_ids = current_membership.visible_locations.active.pluck(:id)
    @orders = receivable_orders(location_ids) if current_organization.feature?("purchasing") && can?("purchasing.receive")
    @received_today = StockMovement.where(organization: current_organization, reason: "receipt", location_id: location_ids,
                                          created_at: current_organization.zone.now.all_day)
                                   .includes(:item, :location, stock_transaction: :user).recent.limit(TODAY_LIMIT).to_a
    # Kept for offline use, with each order's receiving screen, to check deliveries in with no connection (ADR-051).
    response.headers["X-Offline-Cacheable"] = "1"
  end

  private

  # Ordered and not all here yet. Kept to someone's own places, they see the
  # orders shipping there.
  def receivable_orders(location_ids)
    orders = current_organization.purchase_orders.where(status: %w[ordered partially_received]).includes(:vendor, :ship_to_location)
    orders = orders.where(ship_to_location_id: location_ids) if current_membership.restricted_to_locations?
    orders.order(Arel.sql("expected_on ASC NULLS LAST"), :number).to_a
  end
end
