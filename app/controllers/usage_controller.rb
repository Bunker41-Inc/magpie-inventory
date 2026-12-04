# Use stock (ADR-034): "Use on a job" for technicians, "Use for a service" in
# salons and spas. Choose the job (when jobs are on), then scan or search the
# item, or tap a kit, and say how much and from where. Bringing unused stock
# back is the same form with "Brought back unused" ticked. Everything goes
# through Inventory::Adjustment ("Used or sold" / "Returned"), so approvals,
# lots, negative-stock rules and idempotency apply, and a job's costs count it.
class UsageController < ApplicationController
  USUAL_DAYS = 30
  USUAL_LIMIT = 8
  TODAY_LIMIT = 30

  before_action -> { authorize!("stock.adjust") }
  before_action :load_context

  def show
    offline_screen!("use", places: @locations.map(&:id), jobs: @jobs.map { |j| [ j.id, "#{j.reference} · #{j.name}" ] }, job_id: @job&.id,
                           title: current_organization.preset.use_profile[:label])
  end

  def create
    return create_from_kit if @kit
    return redirect_to(usage_path, status: :see_other) unless @item
    returning = params[:returned] == "1"
    @adjustment = Inventory::Adjustment.new(change: returning ? "add" : "remove", quantity: params[:quantity],
                                            reason: returning ? "return" : "usage", note: params[:note])
    @adjustment.assign_attributes(organization: current_organization, actor: current_membership, item: @item, location: @location,
                                  lot: @lot, job: @job, idempotency_key: idempotency_key_param("use"))
    if @item.track_lots? && @lot.nil?
      @adjustment.errors.add(:base, "Choose which lot")
      return render(:show, status: :unprocessable_content)
    end
    if @adjustment.save
      redirect_to usage_path(job_id: @job&.id), notice: item_message(returning), status: :see_other
    else
      render :show, status: :unprocessable_content
    end
  end

  private

  def load_context
    @locations = current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }
    @jobs = current_organization.feature?("jobs") ? current_organization.jobs.open.order(:number).limit(200).to_a : []
    session[:use_job_id] = params[:job_id].presence&.to_i if params.key?(:job_id)
    @job = @jobs.find { |j| j.id == session[:use_job_id] }
    @kit = current_organization.kits.active.includes(lines: :item).find_by(id: params[:kit_id]) if params[:kit_id].present?
    @item = current_organization.items.active.find_by(id: params[:item_id]) if params[:item_id].present? && @kit.nil?
    @location = @locations.find { |l| l.id == params[:location_id].to_i } || default_location
    if @item&.track_lots? && @location
      @lots = @item.lots.ordered_fefo.to_a
      @here = @item.stock_levels.where(location: @location, lot_id: @lots.map(&:id)).pluck(:lot_id, :quantity).to_h
      @lot = @lots.find { |l| l.id == params[:lot_id].to_i } || @lots.find { |l| @here[l.id].to_d.positive? }
    end
    unless @item || @kit
      @query_results = current_organization.items.active.search(params[:q]).ordered.limit(20) if params[:q].present?
      @usual = usual_items
      @kits = current_organization.kits.active.ordered.limit(30).to_a
    end
    @used_today = used_today
  end

  # The place used last (a technician's van, a salon's back bar) when the
  # item is there; otherwise where most of it is; otherwise the first place.
  def default_location
    last = @locations.find { |l| l.id == session[:use_location_id] }
    return last || @locations.first unless @item
    levels = @item.stock_levels.where(location_id: @locations.map(&:id)).where("quantity > 0")
    return last if last && levels.exists?(location_id: last.id)
    levels.order(quantity: :desc).first&.location || last || @locations.first
  end

  def usage_movements = StockMovement.where(organization: current_organization, location_id: @locations.map(&:id))

  def usual_items
    ids = usage_movements.where(reason: "usage", created_at: USUAL_DAYS.days.ago..).group(:item_id)
                         .order(Arel.sql("COUNT(*) DESC"), :item_id).limit(USUAL_LIMIT).pluck(:item_id)
    current_organization.items.active.where(id: ids).index_by(&:id).values_at(*ids).compact
  end

  def used_today
    usage_movements.where(reason: %w[usage return], created_at: current_organization.zone.now.all_day)
                   .includes(:item, :location, stock_transaction: %i[user job]).recent.limit(TODAY_LIMIT).to_a
  end

  # One "Used" removal per line, all or nothing. Lot-tracked lines take the
  # lot here that expires first.
  def create_from_kit
    key = idempotency_key_param("use-kit")
    # Only this kit's own lines are read from the form.
    amounts = @kit.lines.to_h { |line| [ line.id.to_s, params.dig(:lines, line.id.to_s).presence ] }.compact
    pending = 0
    @kit_error = nil
    ActiveRecord::Base.transaction do
      @kit.lines.each do |line|
        amount = Quantity.parse(amounts.fetch(line.id.to_s, line.quantity).to_s)
        next if amount.nil? || amount.zero?
        lot = (fefo_lot(line.item) if line.item.track_lots?)
        if line.item.track_lots? && lot.nil?
          @kit_error = "There's none of #{line.item.name} at #{@location&.name} to use."
          raise ActiveRecord::Rollback
        end
        adjustment = Inventory::Adjustment.new(change: "remove", quantity: amount.to_s("F"), reason: "usage", note: "#{@kit.name}#{" · #{params[:note].strip}" if params[:note].present?}")
        adjustment.assign_attributes(organization: current_organization, actor: current_membership, item: line.item, location: @location,
                                     lot:, job: @job, idempotency_key: "#{key}:#{line.id}")
        unless adjustment.save
          @kit_error = "#{line.item.name}: #{adjustment.errors.full_messages.to_sentence}"
          raise ActiveRecord::Rollback
        end
        pending += 1 if adjustment.pending_approval?
      end
    end
    return render(:show, status: :unprocessable_content) if @kit_error
    session[:use_location_id] = @location&.id
    notice = "Used #{@kit.name}#{" on #{@job.reference}" if @job}."
    notice += " #{pending == 1 ? '1 item waits' : "#{pending} items wait"} for approval." if pending.positive?
    redirect_to usage_path(job_id: @job&.id), notice:, status: :see_other
  end

  def fefo_lot(item)
    item.stock_levels.where(location: @location).where.not(lot_id: nil).where("quantity > 0").includes(:lot)
        .min_by { |s| [ s.lot.expires_on ? 0 : 1, s.lot.expires_on || Date.current, s.lot.number ] }&.lot
  end

  def item_message(returning)
    session[:use_location_id] = @location&.id
    what = "#{helpers.qty(Quantity.parse(@adjustment.quantity), @item)} of #{@item.name}"
    return "#{what} sent for approval (#{@adjustment.request.reference}). Stock changes once it's approved." if @adjustment.pending_approval?
    returning ? "#{what} brought back to #{@location.name}." : "Used #{what}#{" on #{@job.reference}" if @job}."
  end
end
