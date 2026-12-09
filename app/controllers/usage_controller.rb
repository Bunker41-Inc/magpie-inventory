# Use stock (ADR-034): "Use on a job" for technicians, "Use for a service" in
# salons and spas. Scan or search the item, or tap a kit, and say how much and
# from where. Bringing unused stock back is the same form with "Brought back
# unused" ticked. Where staff use stock on jobs, an optional job reference (a
# work order or RO number, ADR-064) goes on the change, and the last one this
# person used today is filled in, on any device (StockHabits, ADR-075). The
# places holding the item come first, with how much, and the amount starts at
# this person's usual for the item (ADR-080). Everything goes through
# Inventory::Adjustment ("Used or sold" / "Returned"), so approvals, lots,
# negative-stock rules and idempotency apply.
class UsageController < ApplicationController
  USUAL_DAYS = 30
  USUAL_LIMIT = 8
  TODAY_LIMIT = 30

  before_action -> { authorize!("stock.adjust") }
  before_action :load_context

  def show
    offline_screen!("use", places: @locations.map(&:id), job_reference: current_organization.job_references?,
                           title: current_organization.preset.use_profile[:label])
  end

  def create
    return create_from_kit if @kit
    return redirect_to(usage_path, status: :see_other) unless @item
    returning = params[:returned] == "1"
    @adjustment = Inventory::Adjustment.new(change: returning ? "add" : "remove", quantity: params[:quantity],
                                            reason: returning ? "return" : "usage", note: params[:note], job_reference: @job_reference)
    @adjustment.assign_attributes(organization: current_organization, actor: current_membership, item: @item, location: @location,
                                  lot: @lot, idempotency_key: idempotency_key_param("use"))
    if @item.track_lots? && @lot.nil?
      @adjustment.errors.add(:base, "Choose which lot")
      return render(:show, status: :unprocessable_content)
    end
    if @adjustment.save
      offer_undo(@adjustment)
      offer_kit unless returning || @adjustment.pending_approval?
      redirect_to usage_path, notice: item_message(returning), status: :see_other
    else
      render :show, status: :unprocessable_content
    end
  end

  private

  def load_context
    @locations = current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }
    @job_reference = params.key?(:job_reference) ? params[:job_reference].to_s.squish.presence : stock_habits.job_reference_today
    @kit = current_organization.kits.active.includes(lines: :item).find_by(id: params[:kit_id]) if params[:kit_id].present?
    @item = current_organization.items.active.find_by(id: params[:item_id]) if params[:item_id].present? && @kit.nil?
    @choices = place_choices(@locations, @item)
    @location = @locations.find { |l| l.id == params[:location_id].to_i } || default_location
    @usual_quantity = stock_habits.usual_quantity(@item, %w[usage]) if @item
    @kit_plan = kit_plan if @kit
    if @item&.track_lots? && @location
      @lots = @item.lots.ordered_fefo.to_a
      @here = @item.stock_levels.where(location: @location, lot_id: @lots.map(&:id)).pluck(:lot_id, :quantity).to_h
      @lot = @lots.find { |l| l.id == params[:lot_id].to_i } || @lots.find { |l| @here[l.id].to_d.positive? }
    end
    unless @item || @kit
      search_items_to_pick
      @usual = usual_items
      @kits = current_organization.kits.active.ordered.limit(30).to_a
      @kit_suggestion = Kits::Suggestions.new(current_organization).find(flash[:kit_suggestion]) if flash[:kit_suggestion] && can?("items.manage")
    end
    @used_today = used_today
  end

  # Used on a job, an item that often goes on the same jobs as others: the next screen asks whether to make them a kit
  # (Kits::Suggestions, ADR-080), for people who set kits up.
  def offer_kit
    return unless @job_reference && can?("items.manage")
    suggestion = Kits::Suggestions.new(current_organization).for_item(@item)
    flash[:kit_suggestion] = suggestion.key if suggestion
  end

  # Where this person last took the item from, if there's still some there; else their latest place that has some (a
  # technician's van, a salon's back bar); else where most of it is (Locations::Choices). With none anywhere, or for a
  # kit, the place they used last; otherwise the first place.
  def default_location
    (@item && @choices.default_from) || @locations.find { |l| l.id == stock_habits.recent_place_ids.first } || @locations.first
  end

  def usage_movements = StockMovement.where(organization: current_organization, location_id: @locations.map(&:id))

  def usual_items
    ids = usage_movements.where(reason: "usage", created_at: USUAL_DAYS.days.ago..).group(:item_id)
                         .order(Arel.sql("COUNT(*) DESC"), :item_id).limit(USUAL_LIMIT).pluck(:item_id)
    current_organization.items.active.where(id: ids).index_by(&:id).values_at(*ids).compact
  end

  def used_today
    usage_movements.where(reason: %w[usage return], created_at: current_organization.zone.now.all_day)
                   .includes(:item, :location, stock_transaction: :user).recent.limit(TODAY_LIMIT).to_a
  end

  # Each line from its own place (Kits::Plan): the form's choice, else the one place an older form sent for them all,
  # else where there's enough of it.
  def kit_plan
    places = params[:places].respond_to?(:to_unsafe_h) ? params[:places].to_unsafe_h : {}
    amounts = params[:lines].respond_to?(:to_unsafe_h) ? params[:lines].to_unsafe_h : {}
    everywhere = @locations.find { |l| l.id == params[:location_id].to_i } if params[:location_id].present?
    Kits::Plan.new(kit: @kit, membership: current_membership, locations: @locations, places:, amounts:, everywhere:)
  end

  # One "Used" removal per line, each from its own place, all or nothing. Lot-tracked lines take the lot there that
  # expires first and has enough.
  def create_from_kit
    key = idempotency_key_param("use-kit")
    adjustments = []
    @kit_error = kit_amount_error
    ActiveRecord::Base.transaction do
      @kit_plan.lines.each do |line|
        next if line.skipped? || @kit_error
        item = line.item
        lot = (@kit_plan.lot_for(line) if item.track_lots?)
        if item.track_lots? && lot.nil?
          @kit_error = "There's none of #{item.name} at #{helpers.location_short_label(line.location)} to use."
          raise ActiveRecord::Rollback
        end
        adjustment = Inventory::Adjustment.new(change: "remove", quantity: line.quantity.to_s("F"), reason: "usage", note: "#{@kit.name}#{" · #{params[:note].strip}" if params[:note].present?}",
                                               job_reference: @job_reference)
        adjustment.assign_attributes(organization: current_organization, actor: current_membership, item:, location: line.location,
                                     lot:, idempotency_key: "#{key}:#{line.kit_line.id}")
        unless adjustment.save
          @kit_error = "#{item.name}: #{adjustment.errors.full_messages.to_sentence}"
          raise ActiveRecord::Rollback
        end
        adjustments << adjustment
      end
    end
    @kit_error ||= "Nothing to use: every amount is 0." if adjustments.empty?
    return render(:show, status: :unprocessable_content) if @kit_error
    pending = adjustments.count(&:pending_approval?)
    notice = "Used #{@kit.name}#{" on #{@job_reference}" if @job_reference}."
    notice += " #{pending == 1 ? '1 item waits' : "#{pending} items wait"} for approval." if pending.positive?
    offer_undo(adjustments)
    redirect_to usage_path, notice:, status: :see_other
  end

  # Only this kit's own lines are read from the form; a blank amount is the kit's own, 0 leaves the line out.
  def kit_amount_error
    @kit_plan.lines.each do |line|
      typed = params.dig(:lines, line.kit_line.id.to_s).presence
      next unless typed
      amount = Quantity.parse(typed.to_s)
      return "#{line.item.name}: enter a number like 2 or 2.5, or 0 to leave it out." if amount.nil? || amount.negative?
    end
    nil
  end

  def item_message(returning)
    what = "#{helpers.qty(Quantity.parse(@adjustment.quantity), @item)} of #{@item.name}"
    return "#{what} sent for approval (#{@adjustment.request.reference}). Stock changes once it's approved." if @adjustment.pending_approval?
    returning ? "#{what} brought back to #{helpers.location_short_label(@location)}." : "Used #{what}#{" on #{@job_reference}" if @job_reference}."
  end
end
