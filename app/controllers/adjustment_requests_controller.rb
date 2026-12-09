# Stock changes waiting for approval. Approvers review requests at the
# locations they can approve; everyone else sees only their own requests.
class AdjustmentRequestsController < ApplicationController
  TABS = %w[pending decided mine].freeze

  before_action :require_access
  before_action :set_adjustment_request, only: %i[show approve reject cancel]

  def index
    @reviewer = reviewer?
    @tab = params[:tab].presence_in(TABS) || (@reviewer ? "pending" : "mine")
    @tab = "mine" unless @reviewer
    scope = current_organization.adjustment_requests.includes(:item, :location, :lot, :requested_by, :decided_by).recent
    scope = case @tab
    when "mine" then scope.where(requested_by: current_user)
    when "pending" then waiting_for_me(scope)
    else reviewable(scope).decided
    end
    @page = Paginator.new(scope, page: params[:page])
    @pending_count = waiting_for_me(current_organization.adjustment_requests).count if @reviewer
    # Their own, which someone else has to approve: under Mine, said on Waiting.
    @own_waiting = current_organization.adjustment_requests.pending.where(requested_by: current_user).count if @reviewer && !current_organization.allow_self_approval
    return unless @tab == "pending"
    @current_quantities = AdjustmentRequest.current_quantities(@page.records)
    @selectable_ids = @page.records.reject { |r| Inventory::AdjustmentApproval.own_request?(r, current_membership) }.map(&:id)
  end

  def show
    @can_review = Inventory::AdjustmentApproval.can_review?(@adjustment_request, current_membership)
    @own_request = Inventory::AdjustmentApproval.own_request?(@adjustment_request, current_membership)
    # What the approver needs to decide (ADR-079); the requester has no use for it.
    @context = Inventory::ApprovalContext.new(@adjustment_request) if @can_review
  end

  def approve
    Inventory::AdjustmentApproval.approve!(request: @adjustment_request, actor: current_membership, note: params[:note])
    redirect_to after_decision_path, notice: "#{@adjustment_request.reference} approved — #{@adjustment_request.item.name} updated.", status: :see_other
  rescue Inventory::AdjustmentApproval::Error => e
    redirect_to adjustment_request_path(@adjustment_request), alert: e.message, status: :see_other
  end

  # Approves the requests ticked on the Waiting list. Each is approved on its
  # own; any that can't be are left waiting and listed in the alert.
  def approve_selected
    raise Authorization::NotAuthorized, "You can't approve stock changes" unless reviewer?
    ids = Array(params[:ids]).compact_blank.map(&:to_i).uniq
    if ids.empty?
      return redirect_to(adjustment_requests_path, alert: "Select the requests to approve.", status: :see_other)
    elsif ids.size > Inventory::AdjustmentApproval::BULK_LIMIT
      return redirect_to(adjustment_requests_path, alert: "Approve up to #{Inventory::AdjustmentApproval::BULK_LIMIT} requests at a time.", status: :see_other)
    end

    requests = reviewable(current_organization.adjustment_requests).where(id: ids).includes(:item, :location, :lot, :requested_by).to_a
    result = Inventory::AdjustmentApproval.approve_many!(requests:, actor: current_membership, note: params[:note])
    flash[:notice] = "Approved #{helpers.pluralize(result.approved.size, 'request')} — stock updated." if result.approved.any?
    problems = result.failed.map { |request, message| "#{request.reference}: #{message}" }
    problems << "#{helpers.pluralize(ids.size - requests.size, 'request')} couldn't be found" if requests.size < ids.size
    if problems.any?
      shown = problems.first(4)
      shown << "and #{problems.size - shown.size} more" if problems.size > shown.size
      flash[:alert] = "#{result.failed.size + ids.size - requests.size} not approved. #{shown.join('; ')}"
    end
    redirect_to adjustment_requests_path(tab: "pending"), status: :see_other
  end

  def reject
    Inventory::AdjustmentApproval.reject!(request: @adjustment_request, actor: current_membership, reason: params[:reason])
    redirect_to after_decision_path, notice: "#{@adjustment_request.reference} rejected. Stock wasn't changed.", status: :see_other
  rescue Inventory::AdjustmentApproval::Error => e
    redirect_to adjustment_request_path(@adjustment_request), alert: e.message, status: :see_other
  end

  def cancel
    Inventory::AdjustmentApproval.cancel!(request: @adjustment_request, actor: current_membership)
    redirect_to adjustment_request_path(@adjustment_request), notice: "Request withdrawn.", status: :see_other
  rescue Inventory::AdjustmentApproval::Error => e
    redirect_to adjustment_request_path(@adjustment_request), alert: e.message, status: :see_other
  end

  private

  def reviewer? = can?(Inventory::AdjustmentApproval::PERMISSION)

  def require_access
    raise Authorization::NotAuthorized unless reviewer? || can?("stock.adjust")
  end

  # Requests at locations where this member can approve (the permission comes
  # from the role; location restrictions narrow where it applies).
  def reviewable(scope)
    reviewer? ? scope.visible_to(current_membership) : scope.none
  end

  # Waiting, and this member can decide them: not their own while self-approval is off.
  def waiting_for_me(scope) = reviewer? ? scope.awaiting_approval_by(current_membership) : scope.none

  # Only the requester and people who can review it may see a request.
  def set_adjustment_request
    @adjustment_request = current_organization.adjustment_requests.find(params[:id])
    visible = @adjustment_request.requested_by_id == current_user.id ||
              Inventory::AdjustmentApproval.can_review?(@adjustment_request, current_membership)
    raise ActiveRecord::RecordNotFound unless visible
  end

  # Approvers working through a queue go straight to the next request.
  def after_decision_path
    following = waiting_for_me(current_organization.adjustment_requests).where.not(id: @adjustment_request.id).order(:created_at).first
    following ? adjustment_request_path(following) : adjustment_requests_path
  end
end
