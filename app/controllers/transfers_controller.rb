# Move stock: from a place that has some (where this person last took it from, else their latest place, else where most
# of it is) to another (the last place they moved something to, Locations::Choices, ADR-075). Saving comes back to
# "which item?" for the next one.
class TransfersController < ApplicationController
  before_action -> { authorize!("stock.move") }
  before_action :load_context

  def new
    offline_screen!("move", places: @locations.map(&:id))
    return render(:pick_item) unless @item
    @transfer = Inventory::Transfer.new(quantity: params[:quantity], note: params[:note])
    assign_context(@transfer)
  end

  def create
    return redirect_to(new_transfer_path) unless @item
    @transfer = Inventory::Transfer.new(transfer_params)
    assign_context(@transfer)
    @transfer.idempotency_key = idempotency_key_param("transfer")
    if @transfer.save
      offer_undo(@transfer)
      # How many, and from where: "Moved 2 ea of Gloves from Shop to Van 2."
      moved = @transfer.unit_ids.present? ? helpers.pluralize(Array(@transfer.unit_ids).size, "unit") : helpers.qty(Quantity.parse(@transfer.quantity.to_s), @item)
      redirect_to new_transfer_path, notice: "Moved #{moved} of #{@item.name} from #{helpers.location_short_label(@from_location)} to #{helpers.location_short_label(@to_location)}.", status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  private

  def load_context
    @item = current_organization.items.find(params[:item_id]) if params[:item_id].present?
    @locations = current_membership.visible_locations.active.ordered.select { |l| can?("stock.move", location: l) }
    @sources = @item ? @item.stock_levels.where(location_id: @locations.map(&:id)).where("quantity > 0").includes(:location, :lot).then { |levels| helpers.location_labels.sort(levels, &:location) } : []
    @choices = place_choices(@locations, @item)
    @from_location = current_membership.visible_locations.find_by(id: params[:from_location_id]) if params[:from_location_id].present?
    @from_location ||= @choices.default_from if @item
    @to_location = current_membership.visible_locations.find_by(id: params[:to_location_id]) if params[:to_location_id].present?
    @to_location ||= @choices.default_destination(except: @from_location) if @item && request.get?
    # A lot-tracked item then picks one of the place's lots, first to expire first.
    if @item&.track_lots?
      @lot_levels = @sources.select { |s| s.location_id == @from_location&.id && s.lot }
                            .sort_by { |s| [ s.lot.expires_on ? 0 : 1, s.lot.expires_on || Date.current, s.lot.number ] }
      @lot = @lot_levels.find { |s| s.lot_id.to_s == params[:lot_id].to_s }&.lot || @lot_levels.first&.lot
    end
    search_items_to_pick if @item.nil?
    # A count still open where this item is moving from: say it's fine, so nobody wonders whether the count goes wrong.
    if @item && @from_location
      @open_counts = current_organization.stock_counts.where(status: %w[in_progress in_review])
                                         .where(id: StockCountLine.where(item_id: @item.id, location_id: @from_location.id).select(:stock_count_id)).limit(3).to_a
    end
  end

  def assign_context(transfer)
    transfer.organization = current_organization
    transfer.actor = current_membership
    transfer.item = @item
    transfer.from_location = @from_location
    transfer.to_location = @to_location
    transfer.lot = @lot
    transfer.unit_ids = params[:unit_ids]
  end

  def transfer_params
    params.expect(transfer: %i[quantity note])
  end
end
