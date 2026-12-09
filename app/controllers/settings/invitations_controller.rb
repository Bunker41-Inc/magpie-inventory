module Settings
  class InvitationsController < BaseController
    not_in_demo :create # ADR-035: shared logins
    before_action -> { authorize!("members.manage") }
    rate_limit to: 30, within: 1.hour, only: :create, by: -> { current_user.id }

    # Addresses in one go: a team's worth, not a mailing list.
    MAX_AT_ONCE = 25

    def new
      # Cafés and restaurants mostly invite shift staff: Crew (ADR-033).
      @invitation = current_organization.invitations.build(role: current_organization.default_invite_role)
      @roles = grantable_roles
    end

    # One address or several, separated by commas, spaces or new lines, all with the same role. Either every
    # invitation goes or none does, so nobody gets a second invitation when the list is sent again, fixed.
    def create
      @roles = grantable_roles
      @emails = emails_param
      @invitation = build_invitation(@emails.first)
      unless @invitation.role && @invitation.role.grantable_by?(current_membership)
        raise Authorization::NotAuthorized, "You can't invite someone with more access than you have"
      end
      @problems = problems
      return render(:new, status: :unprocessable_content) if @problems.any?

      invitations = @emails.map { |email| build_invitation(email) }
      Invitation.transaction { invitations.each(&:save!) }
      invitations.each do |invitation|
        InvitationMailer.with(invitation:, token: invitation.token).invite.deliver_later
        AuditEvent.record("invitation.created", auditable: invitation, data: { email: invitation.email, role: invitation.role.key })
      end
      notice = invitations.one? ? "Invitation sent to #{invitations.first.email}." : "#{invitations.size} invitations sent: #{invitations.map(&:email).to_sentence}."
      redirect_to settings_members_path, notice:
    end

    def destroy
      invitation = current_organization.invitations.find(params[:id])
      invitation.revoke!
      AuditEvent.record("invitation.revoked", auditable: invitation)
      redirect_to settings_members_path, notice: "Invitation cancelled.", status: :see_other
    end

    private

    def grantable_roles = current_organization.roles.ordered.select { |r| r.grantable_by?(current_membership) }

    # "invitation[emails]" from the form, or one "invitation[email]".
    def emails_param
      raw = params.dig(:invitation, :emails).presence || params.dig(:invitation, :email)
      raw.to_s.split(/[\s,;]+/).map { |email| email.strip.downcase.delete_prefix("<").delete_suffix(">") }.compact_blank.uniq
    end

    # What stops the invitations, in plain words, address by address.
    def problems
      return [ "Enter an email address." ] if @emails.empty?
      return [ "That's more than #{MAX_AT_ONCE} addresses. Send them in smaller groups." ] if @emails.size > MAX_AT_ONCE
      unless current_organization.within_limit?(:members, adding: @emails.size)
        left = [ current_organization.entitlement(:members) - current_organization.usage(:members), 0 ].max
        return [ "Your plan's member limit has been reached#{": there's room for #{left} more" if left.positive?}." ]
      end
      members = current_organization.memberships.active.joins(:user).where(users: { email: @emails }).pluck("users.email")
      @emails.filter_map do |email|
        next "#{email} is already in #{current_organization.name}." if members.include?(email)
        invitation = build_invitation(email)
        next if invitation.valid?
        invitation.errors.where(:email).any? ? "#{email} doesn't look like an email address." : "#{email}: #{invitation.errors.full_messages.to_sentence}."
      end
    end

    # Not through the association, so a list with a problem leaves nothing behind on the organization.
    def build_invitation(email) = Invitation.new(invitation_params.merge(organization: current_organization, invited_by: current_user, email:))

    def invitation_params
      @invitation_params ||= begin
        permitted = params.expect(invitation: [ :role_id, :message, { location_ids: [] } ])
        permitted[:location_ids] = Array(permitted[:location_ids]).compact_blank.map(&:to_i)
        permitted[:role] = current_organization.roles.find_by(id: permitted.delete(:role_id))
        permitted
      end
    end
  end
end
