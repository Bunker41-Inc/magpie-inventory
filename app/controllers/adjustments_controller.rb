# Update stock: add, remove or set an item's quantity at a place. From Delivery arrived (return_to=deliveries) it's
# "Add what came in": only where it went, how many, and the lot and its expiry, always added as Received, so one wrong
# tap can't overwrite stock (ADR-075). The places holding the item come first, with how much (Locations::Choices).
class AdjustmentsController < ApplicationController
  before_action -> { authorize!("stock.adjust") }
  before_action :load_context
  before_action :load_approval_notice, only: %i[new create]

  def new
    offline_screen!("adjust", places: @locations.map(&:id), reasons: Inventory::Adjustment::CHANGES.to_h { |c| [ c, reason_options(Inventory::Adjustment.reasons_for(c)) ] })
    return render(:pick_item) unless @item
    change = @delivery ? "add" : params[:change].presence_in(Inventory::Adjustment::CHANGES) || "add"
    # A link can start on a reason, like "Returned".
    reason = params[:reason].presence_in(Inventory::Adjustment.reasons_for(change)) || (change == "remove" ? "usage" : "receipt")
    reason = "receipt" if @delivery
    # Use stock sends a serial-numbered item here with its job reference (ADR-064). A changed place keeps what was typed.
    @adjustment = Inventory::Adjustment.new(change:, reason:, job_reference: params[:job_reference].presence, quantity: params[:quantity].presence,
                                            note: params[:note].presence)
    assign_context(@adjustment)
    @adjustment.expected_quantity = @adjustment.current_quantity.to_s
  end

  def create
    return redirect_to(new_adjustment_path) unless @item
    @adjustment = Inventory::Adjustment.new(adjustment_params)
    # What came in is always added, as Received: the delivery form has no other choice to make.
    @adjustment.assign_attributes(change: "add", reason: "receipt", note: nil, job_reference: nil) if @delivery
    @adjustment.require_expiry = true
    assign_context(@adjustment)
    @adjustment.idempotency_key = idempotency_key_param("adjustment")
    if @adjustment.save
      offer_undo(@adjustment)
      message = if @adjustment.pending_approval?
        "Sent for approval (#{@adjustment.request.reference}). Stock will change once it's approved."
      elsif @adjustment.result.noop?
        "No change — #{@item.name} already had that quantity."
      elsif @delivery
        delivered_message
      else
        "#{@item.name} updated."
      end
      redirect_to return_path || item_path(@item), notice: message, status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  private

  def load_context
    @delivery = params[:return_to] == "deliveries"
    @item = current_organization.items.find(params[:item_id]) if params[:item_id].present?
    @locations = current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }
    @choices = place_choices(@locations, @item)
    @location = current_membership.visible_locations.find_by(id: params[:location_id]) if params[:location_id].present?
    @location ||= default_location
    @lot = @item.lots.find_by(id: params[:lot_id]) if @item&.track_lots? && params[:lot_id].present?
    search_items_to_pick if @item.nil?
  end

  # Only places this app knows: a named place, or one of these paths.
  def return_path
    return deliveries_path if params[:return_to] == "deliveries"
    params[:return_to].presence_in([ location_path(@location), new_adjustment_path ])
  end

  def load_approval_notice
    @approval_notice = Inventory::AdjustmentApproval.notice_for(organization: current_organization, actor: current_membership, location: @location)
  end

  # Where this person last took it from, if there's still some there; else their latest place that has some; else where
  # most of it is (Locations::Choices); else the first place.
  def default_location
    return @locations.first unless @item
    @choices.default_from || @locations.first
  end

  # "Added 6 ea of Oat milk, lot B15, to Fridge."
  def delivered_message
    lot = @adjustment.lot&.number || @adjustment.lot_number.to_s.strip.presence
    "Added #{helpers.qty(Quantity.parse(@adjustment.quantity), @item)} of #{@item.name}#{", lot #{lot}," if lot} to #{helpers.location_short_label(@location)}."
  end

  def assign_context(adjustment)
    adjustment.organization = current_organization
    adjustment.actor = current_membership
    adjustment.item = @item
    adjustment.location = @location
    adjustment.lot = @lot
    adjustment.unit_ids = params[:unit_ids]
  end

  def adjustment_params
    params.expect(adjustment: %i[change quantity reason note expected_quantity lot_number lot_expires_on serial_numbers job_reference])
  end
end
