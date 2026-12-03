module Settings
  class OrganizationsController < BaseController
    before_action :require_settings!

    def show
      @organization = current_organization
    end

    def update
      @organization = current_organization
      attrs = params.expect(organization: [ :name, :currency, :time_zone, *Organization::SETTINGS.keys, { features: [] } ])
      attrs[:features] = Array(attrs[:features]).compact_blank if attrs.key?(:features)
      attrs.delete(:name) if demo_account? # everyone signed in to it sees the name (ADR-046)
      if @organization.update(attrs)
        AuditEvent.record_changes("organization.updated", @organization)
        redirect_to settings_organization_path, notice: "Settings saved."
      else
        render :show, status: :unprocessable_content
      end
    end
  end
end
