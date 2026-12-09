module Settings
  class MembersController < BaseController
    not_in_demo :update, :destroy # ADR-035: shared logins
    before_action -> { authorize!("members.manage") }
    before_action :set_membership, only: %i[edit update destroy]

    def index
      @memberships = current_organization.memberships.includes({ user: { avatar_attachment: :blob } }, :role, membership_locations: :location).order("users.name").references(:users)
      @invitations = current_organization.invitations.pending.includes(:role, :invited_by).order(created_at: :desc)
      @invite_links = current_organization.invite_links.active.includes(:role, :created_by).order(created_at: :desc)
    end

    def edit
      @roles = grantable_roles
    end

    def update
      role = current_organization.roles.find(params.dig(:membership, :role_id))
      raise Authorization::NotAuthorized, "You can't give someone more access than you have" unless role.grantable_by?(current_membership)
      raise Authorization::NotAuthorized, "Only owners can change another owner" if @membership.owner? && !current_membership.owner?

      location_ids = Array(params.dig(:membership, :location_ids)).compact_blank.map(&:to_i)
      locations = current_organization.locations.where(id: location_ids)
      Membership.transaction do
        @membership.update!(role:, status: params.dig(:membership, :status).presence_in(Membership::STATUSES) || @membership.status)
        @membership.membership_locations.where.not(location_id: locations.select(:id)).delete_all
        locations.each { |loc| @membership.membership_locations.find_or_create_by!(organization: current_organization, location: loc) }
      end
      revoke_access!(@membership.user) if @membership.status == "suspended"
      AuditEvent.record("membership.updated", auditable: @membership, data: { role: role.key, status: @membership.status, location_ids: })
      redirect_to settings_members_path, notice: "#{@membership.name}'s access was updated."
    rescue ActiveRecord::RecordInvalid => e
      @roles = grantable_roles
      flash.now[:alert] = e.record.errors.full_messages.to_sentence
      render :edit, status: :unprocessable_content
    end

    def destroy
      if @membership.user_id == current_user.id
        redirect_to settings_members_path, alert: "You can't remove yourself here.", status: :see_other and return
      end
      raise Authorization::NotAuthorized, "Only owners can remove an owner" if @membership.owner? && !current_membership.owner?
      user = @membership.user
      @membership.destroy!
      revoke_access!(user)
      AuditEvent.record("membership.removed", data: { user_id: user.id, email: user.email })
      # An invite link can't bring them back (ADR-077): only an emailed invitation.
      redirect_to settings_members_path, notice: "#{user.name} was removed.", status: :see_other
    end

    private

    def set_membership
      @membership = current_organization.memberships.find(params[:id])
    end

    def grantable_roles = current_organization.roles.ordered.select { |r| r.grantable_by?(current_membership) }

    # Removing or suspending a member revokes their API/device tokens for this org.
    def revoke_access!(user)
      current_organization.api_tokens.where(user:).active.update_all(revoked_at: Time.current)
    end
  end
end
