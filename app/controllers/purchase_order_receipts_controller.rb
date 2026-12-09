class PurchaseOrderReceiptsController < ApplicationController
  requires_feature :purchasing
  before_action :set_po

  def new
    authorize!("purchasing.receive")
    load_places
    # Kept for offline use: saved with no connection, the receipt waits on the device (offline_form_controller.js, ADR-051).
    response.headers["X-Offline-Cacheable"] = "1" if @po.receivable?
  end

  def create
    location = current_membership.visible_locations.find(params[:location_id])
    result = Purchasing::Receive.call(po: @po, actor: current_membership, location:, quantities: params.fetch(:quantities, {}).to_unsafe_h,
                                      lots: params.fetch(:lots, {}).to_unsafe_h, lot_expiries: params.fetch(:lot_expiries, {}).to_unsafe_h,
                                      serials: params.fetch(:serials, {}).to_unsafe_h, notes: params[:notes],
                                      idempotency_key: idempotency_key_param("receive"))
    notice = result.replayed ? "That receipt was already recorded." : "Received into #{helpers.location_short_label(location)}: #{lines_in}."
    if params[:close_short] == "1" && can?("purchasing.manage") && @po.reload.partially_received?
      Purchasing::Workflow.close!(po: @po, actor: current_membership)
      notice += " Order closed; what didn't arrive is recorded as short."
    end
    redirect_to purchase_order_path(@po), notice:, status: :see_other
  rescue Purchasing::Error, Inventory::Ledger::Error, ActiveRecord::RecordInvalid => e
    load_places
    flash.now[:alert] = e.message
    render :new, status: :unprocessable_content
  end

  private

  def set_po = @po = current_organization.purchase_orders.find(params[:purchase_order_id])

  # Receive into: the order's ship-to place to start with; your recent places first, then the rest (Locations::Choices).
  def load_places
    @locations = current_membership.visible_locations.active.ordered
    @choices = place_choices(@locations)
  end

  # How much of the order is in: "4 of 14 lines in", "all 14 lines in".
  def lines_in
    lines = @po.lines.reload
    done = lines.count { |line| line.quantity_received >= line.quantity_ordered }
    return (done == 1 ? "the order's all in" : "part of the order is in") if lines.size == 1
    done == lines.size ? "all #{lines.size} lines in" : "#{done} of #{lines.size} lines in"
  end
end
