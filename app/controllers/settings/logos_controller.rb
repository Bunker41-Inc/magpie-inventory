module Settings
  # The organization's logo: upload or replace it, or remove it.
  class LogosController < BaseController
    not_in_demo :update # ADR-035: shared logins
    before_action :require_settings!

    def update
      file = params[:logo]
      return redirect_to(settings_organization_path, alert: "Choose an image to upload.", status: :see_other) if file.blank?

      organization = current_organization
      replacing = organization.logo.attached?
      # attach saves the organization; when the image fails validation it saves
      # nothing and the current logo stays.
      if organization.logo.attach(file)
        AuditEvent.record("organization.logo_updated", auditable: organization)
        redirect_to settings_organization_path, notice: replacing ? "Logo replaced." : "Logo added.", status: :see_other
      else
        redirect_to settings_organization_path, alert: organization.errors.full_messages_for(:logo).to_sentence.presence ||
                                                       organization.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy
      current_organization.logo.purge_later
      AuditEvent.record("organization.logo_removed", auditable: current_organization)
      redirect_to settings_organization_path, notice: "Logo removed.", status: :see_other
    end
  end
end
