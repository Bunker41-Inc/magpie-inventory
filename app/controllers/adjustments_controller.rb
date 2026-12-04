class AdjustmentsController < ApplicationController
  before_action -> { authorize!("stock.adjust") }
  before_action :load_context
  before_action :load_approval_notice, only: %i[new create]

  def new
    offline_screen!("adjust", places: @locations.map(&:id), reasons: Inventory::Adjustment::CHANGES.to_h { |c| [ c, reason_options(Inventory::Adjustment.reasons_for(c)) ] })
    return render(:pick_item) unless @item
    change = params[:change].presence_in(Inventory::Adjustment::CHANGES) || "add"
    # A link can start on a reason, like a job's Return unused on "Returned".
    reason = params[:reason].presence_in(Inventory::Adjustment.reasons_for(change)) || (change == "remove" ? "usage" : "receipt")
    @adjustment = Inventory::Adjustment.new(change:, reason:)
    assign_context(@adjustment)
    @adjustment.expected_quantity = @adjustment.current_quantity.to_s
  end

  def create
    return redirect_to(new_adjustment_path) unless @item
    @adjustment = Inventory::Adjustment.new(adjustment_params)
    assign_context(@adjustment)
    @adjustment.idempotency_key = idempotency_key_param("adjustment")
    if @adjustment.save
      message = if @adjustment.pending_approval?
        "Sent for approval (#{@adjustment.request.reference}). Stock will change once it's approved."
      elsif @adjustment.result.noop?
        "No change — #{@item.name} already had that quantity."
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
    @item = current_organization.items.find(params[:item_id]) if params[:item_id].present?
    @locations = current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }
    @location = current_membership.visible_locations.find_by(id: params[:location_id]) if params[:location_id].present?
    @location ||= default_location
    @lot = @item.lots.find_by(id: params[:lot_id]) if @item&.track_lots? && params[:lot_id].present?
    @job = current_organization.jobs.open.find_by(id: params[:job_id]) if params[:job_id].present? && current_organization.feature?("jobs")
    @query_results = current_organization.items.active.search(params[:q]).ordered.limit(20) if @item.nil? && params[:q].present?
  end

  # Only places this app knows: a named place, or one of these paths.
  def return_path
    return deliveries_path if params[:return_to] == "deliveries"
    params[:return_to].presence_in([ location_path(@location), new_adjustment_path ])
  end

  def load_approval_notice
    @approval_notice = Inventory::AdjustmentApproval.notice_for(organization: current_organization, actor: current_membership, location: @location)
  end

  def default_location
    return @locations.first unless @item
    best = @item.stock_levels.where(location_id: @locations.map(&:id)).order(quantity: :desc).first
    best&.location || @locations.first
  end

  def assign_context(adjustment)
    adjustment.organization = current_organization
    adjustment.actor = current_membership
    adjustment.item = @item
    adjustment.location = @location
    adjustment.lot = @lot
    adjustment.unit_ids = params[:unit_ids]
    adjustment.job = @job
  end

  def adjustment_params
    params.expect(adjustment: %i[change quantity reason note expected_quantity lot_number lot_expires_on serial_numbers])
  end
end
