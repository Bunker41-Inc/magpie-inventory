# Log waste (ADR-033), or "Damaged or missing" in shops (ADR-034): what was
# written off, how many, and why, from the business type's reasons (expired,
# went bad, spilled, made wrong; damaged, lost). A removal through Inventory::Adjustment,
# so approvals, lots and the ledger's checks all apply. One page: choose the
# item (scan, search or a usual one), then the form; saving comes back here
# for the next one. The places holding the item come first, with how much
# (Locations::Choices), and a lot past its date starts at all of it; otherwise
# the amount starts at this person's usual for the item (ADR-080).
class WasteController < ApplicationController
  USUAL_DAYS = 30
  USUAL_LIMIT = 8
  TODAY_LIMIT = 30

  before_action -> { authorize!("stock.adjust") }
  before_action :load_context

  def show
    @reason = params[:reason].presence_in(current_organization.write_off_reasons)
    @quantity = params[:quantity].presence || whole_lot || (Quantity.to_api(@usual_quantity) if @usual_quantity) || "1"
    @usual_shown = params[:quantity].blank? && @usual_quantity && @quantity == Quantity.to_api(@usual_quantity) && @usual_quantity != 1
    profile = current_organization.preset.write_off_profile
    offline_screen!("waste", places: @locations.map(&:id), reasons: reason_options(profile[:reasons]),
                             title: profile[:label], question: profile[:question], missing: profile[:missing])
  end

  def create
    return redirect_to(waste_path, status: :see_other) unless @item
    @reason = params[:reason].presence_in(current_organization.write_off_reasons)
    @adjustment = Inventory::Adjustment.new(change: "remove", quantity: params[:quantity], reason: @reason, note: params[:note])
    @adjustment.assign_attributes(organization: current_organization, actor: current_membership, item: @item, location: @location,
                                  lot: @lot, idempotency_key: idempotency_key_param("waste"))
    @adjustment.errors.add(:base, current_organization.preset.write_off_profile[:missing]) if @reason.nil?
    @adjustment.errors.add(:base, "There's none of #{@item.name} at #{@location&.name} to throw out") if @item.track_lots? && @lot.nil?
    return render(:show, status: :unprocessable_content) if @adjustment.errors.any?
    if @adjustment.save
      offer_undo(@adjustment)
      redirect_to waste_path, notice: saved_message, status: :see_other
    else
      render :show, status: :unprocessable_content
    end
  end

  private

  def load_context
    @locations = current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }
    @item = current_organization.items.active.find_by(id: params[:item_id]) if params[:item_id].present?
    if @item
      @choices = place_choices(@locations, @item)
      @location = @locations.find { |l| l.id == params[:location_id].to_i } || default_location
      @usual_quantity = stock_habits.usual_quantity(@item, current_organization.write_off_reasons)
      @lot_levels = lot_levels if @item.track_lots? && @location
      @lot = @item.lots.find_by(id: params[:lot_id]) if @item.track_lots? && params[:lot_id].present?
      @lot ||= @lot_levels&.first&.lot
    else
      search_items_to_pick
      @usual = usual_items
    end
    @wasted_today = wasted_today
  end

  # Where this person last took it from, if there's still some there; else where it is (Locations::Choices); else the
  # first place.
  def default_location = @choices.default_from || @locations.first

  # Throwing out a lot that's past its date, or because it expired (crew Home's "Throw out"): all of it, not 1.
  def whole_lot
    return unless @lot && (@reason == "expired" || @lot.expires_on&.<=(current_organization.zone.today))
    Quantity.to_api(@lot_levels&.find { |level| level.lot_id == @lot.id }&.quantity)
  end

  # Lots here with stock, first to expire first.
  def lot_levels
    @item.stock_levels.where(location: @location).where.not(lot_id: nil).where("quantity > 0").includes(:lot)
         .sort_by { |s| [ s.lot.expires_on ? 0 : 1, s.lot.expires_on || Date.current, s.lot.number ] }
  end

  def waste_movements = StockMovement.where(organization: current_organization, reason: current_organization.write_off_reasons, location_id: @locations.map(&:id))

  # What gets thrown out most here lately: one tap instead of a search.
  def usual_items
    ids = waste_movements.where(created_at: USUAL_DAYS.days.ago..).group(:item_id).order(Arel.sql("COUNT(*) DESC"), :item_id).limit(USUAL_LIMIT).pluck(:item_id)
    current_organization.items.active.where(id: ids).index_by(&:id).values_at(*ids).compact
  end

  def wasted_today
    waste_movements.where(created_at: current_organization.zone.now.all_day).includes(:item, :location, stock_transaction: :user)
                   .recent.limit(TODAY_LIMIT).to_a
  end

  def saved_message
    what = "#{helpers.qty(Quantity.parse(@adjustment.quantity), @item)} of #{@item.name}"
    if @adjustment.pending_approval?
      "#{what} sent for approval (#{@adjustment.request.reference}). Stock changes once it's approved."
    else
      "Logged #{what} as #{StockMovement::REASON_LABELS[@reason].downcase}."
    end
  end
end
