module Settings
  # Owner-only: transfer ownership, schedule or cancel organization deletion.
  class OwnershipController < BaseController
    not_in_demo :transfer, :schedule_deletion # ADR-035: shared logins
    before_action -> { raise Authorization::NotAuthorized, "Only owners can do this" unless current_membership.owner? }

    def transfer
      target = current_organization.memberships.active.where.not(user_id: current_user.id).find(params[:membership_id])
      Membership.transaction do
        target.update!(role: current_organization.role_for(:owner))
        current_membership.update!(role: current_organization.role_for(:admin))
      end
      AuditEvent.record("organization.ownership_transferred", data: { to_user_id: target.user_id })
      redirect_to settings_organization_path, notice: "#{target.name} is now the owner. You're an admin.", status: :see_other
    end

    def schedule_deletion
      unless params[:confirm_name].to_s.strip == current_organization.name
        return redirect_to(settings_organization_path, alert: "Type the organization's name exactly to confirm.", status: :see_other)
      end
      current_organization.update!(deletion_scheduled_at: Organizations::Deletion::GRACE_PERIOD.from_now, deletion_requested_by: current_user)
      AuditEvent.record("organization.deletion_scheduled")
      current_organization.owners.each { |owner| OrganizationMailer.with(organization: current_organization, user: owner).deletion_scheduled.deliver_later }
      redirect_to settings_organization_path, notice: "Deletion scheduled. You can cancel until #{l(current_organization.deletion_scheduled_at.to_date, format: :long)}.", status: :see_other
    end

    def cancel_deletion
      current_organization.update!(deletion_scheduled_at: nil, deletion_requested_by: nil)
      AuditEvent.record("organization.deletion_cancelled")
      redirect_to settings_organization_path, notice: "Deletion cancelled.", status: :see_other
    end
  end
end
