module Settings
  class InvitationsController < BaseController
    not_in_demo :create # ADR-035: shared logins
    before_action -> { authorize!("members.manage") }
    rate_limit to: 30, within: 1.hour, only: :create, by: -> { current_user.id }

    def new
      # Cafés and restaurants mostly invite shift staff: Crew (ADR-033).
      @invitation = current_organization.invitations.build(role: current_organization.default_invite_role)
      @roles = grantable_roles
    end

    def create
      @roles = grantable_roles
      @invitation = current_organization.invitations.build(invitation_params.merge(invited_by: current_user))
      unless @invitation.role && @invitation.role.grantable_by?(current_membership)
        raise Authorization::NotAuthorized, "You can't invite someone with more access than you have"
      end
      if current_organization.respond_to?(:seat_limit_reached?) && current_organization.seat_limit_reached?
        @invitation.errors.add(:base, "Your plan's member limit has been reached")
        return render(:new, status: :unprocessable_content)
      end
      if @invitation.save
        InvitationMailer.with(invitation: @invitation, token: @invitation.token).invite.deliver_later
        AuditEvent.record("invitation.created", auditable: @invitation, data: { email: @invitation.email, role: @invitation.role.key })
        redirect_to settings_members_path, notice: "Invitation sent to #{@invitation.email}."
      else
        render :new, status: :unprocessable_content
      end
    end

    def destroy
      invitation = current_organization.invitations.find(params[:id])
      invitation.revoke!
      AuditEvent.record("invitation.revoked", auditable: invitation)
      redirect_to settings_members_path, notice: "Invitation cancelled.", status: :see_other
    end

    private

    def grantable_roles = current_organization.roles.ordered.select { |r| r.grantable_by?(current_membership) }

    def invitation_params
      permitted = params.expect(invitation: [ :email, :role_id, :message, { location_ids: [] } ])
      permitted[:location_ids] = Array(permitted[:location_ids]).compact_blank.map(&:to_i)
      permitted[:role] = current_organization.roles.find_by(id: permitted.delete(:role_id))
      permitted
    end
  end
end
