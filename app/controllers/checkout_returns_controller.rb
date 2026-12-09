class CheckoutReturnsController < ApplicationController
  requires_feature :checkouts
  before_action :set_checkout

  def new
    @form = Checkouts::CheckIn.new(quantity: Quantity.format(@checkout.outstanding, @checkout.item, unit: false).delete(","))
    load_places
    # Kept for offline use: checked in with no connection, it waits on the device (offline_form_controller.js, ADR-053).
    response.headers["X-Offline-Cacheable"] = "1" if @checkout.open?
  end

  def create
    @form = Checkouts::CheckIn.new(params.expect(check_in: %i[quantity outcome condition notes]))
    @form.checkout = @checkout
    @form.actor = current_membership
    @form.location = current_membership.visible_locations.find_by(id: params[:location_id])
    @form.idempotency_key = idempotency_key_param("checkin")
    load_places
    if @form.save
      redirect_to checkout_path(@checkout), notice: @form.outcome == "lost" ? "Recorded as lost." : "Returned to #{helpers.location_short_label(@form.return_location)}."
    else
      render :new, status: :unprocessable_content
    end
  end

  private

  def set_checkout = @checkout = current_organization.checkouts.find(params[:checkout_id])

  # Back to: where it came from to start with; where the item is first, with how much, then your recent places.
  def load_places
    @locations = current_membership.visible_locations.active.ordered
    @choices = place_choices(@locations, @checkout.item)
  end
end
