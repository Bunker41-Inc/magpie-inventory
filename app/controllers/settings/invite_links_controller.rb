module Settings
  # Invite links (ADR-077), made from the invite form with its role and places, listed on People to copy again or
  # turn off. Only for people who can invite, and never in the shared demo logins: anyone could join anyone's team.
  class InviteLinksController < BaseController
    not_in_demo :create, :destroy # ADR-035, ADR-046: shared logins
    before_action -> { authorize!("members.manage") }
    rate_limit to: 20, within: 1.hour, only: :create, by: -> { current_user.id }

    def create
      permitted = params.fetch(:invitation, {}).permit(:role_id, location_ids: [])
      role = current_organization.roles.find_by(id: permitted[:role_id])
      raise Authorization::NotAuthorized, "You can't invite someone with more access than you have" unless role&.grantable_by?(current_membership)
      return redirect_to(new_settings_invitation_path, alert: "Your plan's member limit has been reached.", status: :see_other) unless current_organization.within_limit?(:members)

      days = params[:link_days].to_i.presence_in(InviteLink::EXPIRY_CHOICES.values) || InviteLink::DEFAULT_DAYS
      uses = params[:link_uses].to_i.presence_in(InviteLink::USES_CHOICES) || InviteLink::DEFAULT_USES
      link = current_organization.invite_links.new(role:, created_by: current_user, max_uses: uses, expires_at: days.days.from_now,
                                                   location_ids: Array(permitted[:location_ids]).compact_blank.map(&:to_i).uniq)
      if link.save
        AuditEvent.record("invite_link.created", auditable: link, data: { role: role.key, max_uses: uses, expires_at: link.expires_at.iso8601, location_ids: link.location_ids })
        redirect_to settings_members_path(anchor: "invite-link-#{link.id}"), notice: "Invite link ready. Copy it and share it with the people joining as #{role.name}.", status: :see_other
      else
        redirect_to new_settings_invitation_path, alert: link.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy
      link = current_organization.invite_links.find(params[:id])
      link.revoke!
      AuditEvent.record("invite_link.revoked", auditable: link, data: { role: link.role.key, uses: link.uses_count })
      redirect_to settings_members_path, notice: "Invite link turned off. Nobody else can join with it.", status: :see_other
    end
  end
end
