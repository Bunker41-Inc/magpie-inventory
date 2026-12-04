class PickListsController < ApplicationController
  requires_feature :pick_lists
  before_action :set_list, except: %i[index new create]
  before_action -> { authorize!("picking.manage") }, only: %i[new create edit update destroy]
  rescue_from Picking::Error do |e|
    redirect_to pick_list_path(@list), alert: e.message, status: :see_other
  end

  def index
    @status = params[:status].presence_in(PickList::STATUSES.keys)
    scope = current_organization.pick_lists.includes(:assigned_to, :lines)
    scope = @status ? scope.where(status: @status) : scope.open
    scope = scope.where(assigned_to: current_user) if params[:mine] == "1"
    @page = Paginator.new(scope.recent, page: params[:page])
    response.headers["X-Offline-Cacheable"] = "1" # with each open list, kept for picking offline (ADR-051)
  end

  def show
    @lines = @list.lines.includes(:location, :lot, picked_units: :item_unit, item: [ :unit, :item_barcodes, { photos_attachments: :blob } ])
    levels = StockLevel.where(organization: current_organization, item_id: @lines.map(&:item_id), location_id: @lines.map(&:location_id))
    @available = levels.group(:item_id, :location_id).sum(:quantity)
    @lot_available = levels.where(lot_id: @lines.filter_map(&:lot_id)).group(:item_id, :location_id, :lot_id).sum(:quantity)
    # Kept for picking offline: picks and completing wait on the device (pick_session_controller.js, ADR-051).
    response.headers["X-Offline-Cacheable"] = "1" if (@list.ready? || @list.picking?) && can?("picking.perform")
  end

  def new
    @list = current_organization.pick_lists.build(name: "Pick list – #{Date.current.to_fs(:long)}", job_id: params[:job_id], outcome: "deduct")
    5.times { @list.lines.build }
  end

  def create
    @list = current_organization.pick_lists.build(list_params.merge(created_by: current_user))
    @list.lines.each { |l| l.organization = current_organization }
    if @list.save
      redirect_to pick_list_path(@list), notice: "#{@list.reference} created."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    return redirect_to(pick_list_path(@list), alert: "Only drafts can be edited.") unless @list.draft?
    2.times { @list.lines.build }
  end

  def update
    return redirect_to(pick_list_path(@list), alert: "Only drafts can be edited.", status: :see_other) unless @list.draft?
    @list.assign_attributes(list_params)
    @list.lines.each { |l| l.organization ||= current_organization }
    if @list.save
      redirect_to pick_list_path(@list), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    raise Picking::Error, "Only drafts can be deleted — cancel it instead" unless @list.draft?
    @list.destroy!
    AuditEvent.record("pick_list.deleted", data: { reference: @list.reference, name: @list.name })
    redirect_to pick_lists_path, notice: "#{@list.reference} deleted.", status: :see_other
  end

  def ready
    Picking::Workflow.ready!(list: @list, actor: current_membership)
    redirect_to pick_list_path(@list), notice: "Ready to pick. The stock is reserved.", status: :see_other
  end

  def complete
    Picking::Workflow.complete!(list: @list, actor: current_membership, shortage_reason: params[:shortage_reason])
    redirect_to pick_list_path(@list), notice: "Completed. Stock was updated.", status: :see_other
  end

  def cancel
    Picking::Workflow.cancel!(list: @list, actor: current_membership)
    redirect_to pick_list_path(@list), notice: "Cancelled. Reservations released.", status: :see_other
  end

  def sheet
    send_data Picking::Sheet.render(@list), filename: "#{@list.reference}.pdf", type: "application/pdf", disposition: "inline"
  end

  private

  def set_list = @list = current_organization.pick_lists.find(params[:id])

  def list_params
    params.expect(pick_list: [ :name, :outcome, :destination_location_id, :job_id, :destination, :assigned_to_id, :due_on, :notes,
                               { lines_attributes: [ [ :id, :item_id, :location_id, :quantity_requested, :_destroy ] ] } ])
  end
end
