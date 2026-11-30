# Magpie staff only (ADR-029): the organizations whose owners have granted
# support access, opening one with a reason (the owners are emailed), and
# leaving. Everyone else gets a 404.
class SupportSessionsController < ApplicationController
  layout "auth"
  before_action -> { raise ActiveRecord::RecordNotFound unless current_user.staff? }

  def index
    @grants = SupportGrant.active.includes(:organization, :granted_by).order(:expires_at)
    @open = current_user.support_sessions.open.includes(:organization, :grant).select(&:active?).index_by(&:organization_id)
    @eligible = Support.eligible?(current_user)
  end

  def create
    organization = Organization.find(params[:organization_id])
    Support.start!(user: current_user, organization:, reason: params[:reason].to_s.strip)
    redirect_to organization_root_path(organization), notice: "You're in #{organization.name} as support. The owners have been emailed.", status: :see_other
  rescue Authorization::NotAuthorized, ActiveRecord::RecordInvalid => e
    redirect_to support_sessions_path(script_name: ""), alert: e.message, status: :see_other
  end

  def destroy
    support_session = current_user.support_sessions.find(params[:id]) # the staff member's own, across organizations
    if support_session.ended_at.nil?
      support_session.end!
      AuditEvent.record("support.session_ended", organization: support_session.organization, user: current_user, auditable: support_session)
    end
    redirect_to support_sessions_path(script_name: ""), notice: "You've left #{support_session.organization.name}.", status: :see_other
  end
end
