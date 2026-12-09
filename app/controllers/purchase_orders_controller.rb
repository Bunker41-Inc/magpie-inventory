class PurchaseOrdersController < ApplicationController
  requires_feature :purchasing
  before_action :set_po, except: %i[index new create]
  before_action -> { authorize!("purchasing.manage") }, only: %i[new create edit update destroy notes]
  # Emailing an order reaches whoever the vendor's address names: on shared logins anyone could point it at a stranger.
  not_in_demo :email
  rescue_from Purchasing::Error do |e|
    redirect_to purchase_order_path(@po), alert: e.message, status: :see_other
  end

  def index
    @status = params[:status].presence_in(PurchaseOrder::STATUSES.keys + %w[to_receive late])
    scope = current_organization.purchase_orders.includes(:vendor, :lines)
    # "To receive": everything still on its way, partly received orders included.
    scope = case @status
    when nil then scope.open
    when "to_receive" then scope.where(status: %w[ordered partially_received])
    when "late" then scope.late(current_organization.zone.today) # still on the way, past the day it was expected
    else scope.where(status: @status)
    end
    @page = Paginator.new(scope.recent, page: params[:page])
    # Only what this person can approve (not their own while self-approval is off, ADR-074); their own are said apart.
    if can?("purchasing.approve")
      @waiting = current_organization.purchase_orders.awaiting_approval_by(current_membership).count
      @own_waiting = current_organization.purchase_orders.where(status: "pending_approval", submitted_by: current_user).count unless current_organization.allow_self_approval
    end
  end

  def show
    @receipts = @po.receipts.includes(:location, :received_by, lines: [ :lot, { purchase_order_line: :item } ]).order(:received_at)
    # What came in and is still where it was received, with its usual place (Purchasing::PutAway).
    @put_away = Purchasing::PutAway.new(po: @po, membership: current_membership) if @receipts.any? && can?("stock.move")
  end

  def new
    @po = current_organization.purchase_orders.build(vendor_id: params[:vendor_id], ship_to_location: current_organization.main_location)
    @po.expected_on = @po.vendor&.expected_on(current_organization.zone.today) # after the vendor's lead time (ADR-074)
    @po.lines.build(item_id: params[:item_id]) if params[:item_id]
    3.times { @po.lines.build } if @po.lines.empty?
  end

  def create
    @po = current_organization.purchase_orders.build(po_params.merge(created_by: current_user))
    @po.lines.each { |l| l.organization = current_organization }
    # Left empty: after the vendor's lead time, if it has one (ADR-074).
    @po.expected_on ||= @po.vendor&.expected_on(current_organization.zone.today) if @po.vendor&.organization_id == current_organization.id
    if @po.save
      Purchasing::OnOrder.changed!(current_organization, @po.lines.map(&:item_id))
      AuditEvent.record("purchase_order.created", auditable: @po)
      redirect_to purchase_order_path(@po), notice: "#{@po.reference} saved as a draft."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    return redirect_to(purchase_order_path(@po), alert: "Only drafts can be edited.") unless @po.editable?
    @po.lines.build
  end

  def update
    return redirect_to(purchase_order_path(@po), alert: "Only drafts can be edited.", status: :see_other) unless @po.editable?
    items_before = @po.lines.map(&:item_id)
    @po.assign_attributes(po_params)
    @po.lines.each { |l| l.organization ||= current_organization }
    if @po.save
      Purchasing::OnOrder.changed!(current_organization, items_before | @po.lines.reload.map(&:item_id))
      redirect_to purchase_order_path(@po), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Internal notes stay open after an order is sent: when the delivery is coming, what the vendor said. A draft
  # changes them on its own form.
  def notes
    return redirect_to(edit_purchase_order_path(@po), status: :see_other) if @po.editable?
    @po.update!(notes: params.dig(:purchase_order, :notes).to_s.strip.presence)
    AuditEvent.record("purchase_order.notes_changed", auditable: @po)
    redirect_to purchase_order_path(@po), notice: "Notes saved.", status: :see_other
  end

  def destroy
    if @po.draft?
      items = @po.lines.map(&:item_id)
      @po.destroy!
      Purchasing::OnOrder.changed!(current_organization, items)
      redirect_to purchase_orders_path, notice: "Draft deleted.", status: :see_other
    else
      redirect_to purchase_order_path(@po), alert: "Only drafts can be deleted.", status: :see_other
    end
  end

  def submit
    Purchasing::Workflow.submit!(po: @po, actor: current_membership)
    redirect_to purchase_order_path(@po), notice: @po.pending_approval? ? "Sent for approval." : "Approved — ready to order.", status: :see_other
  end

  def approve
    Purchasing::Workflow.approve!(po: @po, actor: current_membership)
    redirect_to purchase_order_path(@po), notice: "Approved.", status: :see_other
  end

  def reject
    Purchasing::Workflow.reject!(po: @po, actor: current_membership, reason: params[:reason])
    redirect_to purchase_order_path(@po), notice: "Sent back to draft.", status: :see_other
  end

  def mark_ordered
    Purchasing::Workflow.mark_ordered!(po: @po, actor: current_membership, expected_on: expected_on_param)
    redirect_to purchase_order_path(@po), notice: "Marked as ordered#{", expected #{l(@po.expected_on, format: :long)}" if @po.expected_on}.", status: :see_other
  end

  # Sends the PDF to the address on the vendor's record, with a copy to you, and marks the order ordered (ADR-074).
  def email
    Purchasing::Workflow.email_to_vendor!(po: @po, actor: current_membership, expected_on: expected_on_param)
    redirect_to purchase_order_path(@po), notice: "Emailed to #{@po.emailed_to}, with a copy to you. Marked as ordered.", status: :see_other
  end

  def close
    Purchasing::Workflow.close!(po: @po, actor: current_membership)
    redirect_to purchase_order_path(@po), notice: "Closed.", status: :see_other
  end

  def cancel
    Purchasing::Workflow.cancel!(po: @po, actor: current_membership)
    redirect_to purchase_order_path(@po), notice: "Cancelled.", status: :see_other
  end

  def pdf
    send_data Purchasing::Pdf.render(@po, show_cost: can?("stock.view_cost") || can?("purchasing.manage")), filename: "#{@po.reference}.pdf",
              type: "application/pdf", disposition: "inline"
  end

  private

  def set_po = @po = current_organization.purchase_orders.find(params[:id])

  def expected_on_param
    Date.iso8601(params[:expected_on].to_s) if params[:expected_on].present?
  rescue Date::Error
    raise Purchasing::Error, "Enter the expected date as a date"
  end

  def po_params
    params.expect(purchase_order: [ :vendor_id, :ship_to_location_id, :expected_on, :tax, :shipping, :discount, :notes, :vendor_notes,
                                    { lines_attributes: [ [ :id, :item_id, :quantity_ordered, :unit_cost, :units_per_package, :vendor_sku, :_destroy ] ] } ])
  end
end
