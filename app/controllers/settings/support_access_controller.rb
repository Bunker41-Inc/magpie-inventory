module Settings
  # Owners let Magpie support into the organization for a while, see each time
  # it was used and why, and can end it at any time (ADR-029).
  class SupportAccessController < BaseController
    not_in_demo :create # ADR-035: shared logins
    before_action -> { raise Authorization::NotAuthorized, "Only owners can do this" unless current_membership.owner? }

    def show
      @grant = SupportGrant.current_for(current_organization)
      @sessions = current_organization.support_sessions.includes(:user, grant: :granted_by).order(started_at: :desc).limit(20)
    end

    def create
      grant = SupportGrant.grant!(organization: current_organization, by: current_user, access: params[:access], days: params[:days], note: params[:note])
      AuditEvent.record("support.access_granted", auditable: grant, data: { access: grant.access, expires_at: grant.expires_at })
      redirect_to settings_support_access_path, notice: "Support can open #{current_organization.name} until #{l(grant.expires_at, format: :long)}. You'll get an email each time they do.", status: :see_other
    rescue ArgumentError, ActiveRecord::RecordInvalid => e
      redirect_to settings_support_access_path, alert: e.message, status: :see_other
    end

    def destroy
      SupportGrant.current_for(current_organization)&.revoke!(by: current_user)
      redirect_to settings_support_access_path, notice: "Support access ended.", status: :see_other
    end
  end
end
