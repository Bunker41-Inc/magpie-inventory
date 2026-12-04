module Settings
  class RolesController < BaseController
    # ADR-046: a role change (crew screens for the Owner, say) would change the app for everyone in the demo account.
    not_in_demo_account :new, :create, :update, :destroy
    before_action -> { authorize!("members.manage") }
    before_action :set_role, only: %i[show edit update destroy]

    def index = @roles = current_organization.roles.ordered.includes(:memberships)
    def show = redirect_to(edit_settings_role_path(@role))
    # from: start from an existing role's permissions ("Copy to a new role").
    def new
      source = current_organization.roles.find_by(id: params[:from])
      @role = current_organization.roles.build(name: source && "#{source.name} (copy)", description: source&.description,
                                               permissions: source&.permissions || Permissions::SYSTEM_ROLES["member"][:permissions])
    end

    def create
      @role = current_organization.roles.build(role_params)
      ensure_grantable!(@role)
      if @role.save
        AuditEvent.record("role.created", auditable: @role, data: { permissions: @role.permissions })
        redirect_to settings_roles_path, notice: "Role created."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      # Built-in roles keep their permissions; only the crew screens switch changes.
      if @role.system?
        @role.crew_screens = params.dig(:role, :crew_screens) == "1"
        @role.crew_jobs = crew_jobs_param if params[:role]&.key?(:crew_jobs)
      else
        @role.assign_attributes(role_params)
      end
      ensure_grantable!(@role)
      if @role.save
        AuditEvent.record_changes("role.updated", @role)
        redirect_to settings_roles_path, notice: "Role saved."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if @role.system? || @role.memberships.exists?
        redirect_to settings_roles_path, alert: "Roles in use or built-in roles can't be deleted.", status: :see_other
      else
        @role.destroy!
        redirect_to settings_roles_path, notice: "Role deleted.", status: :see_other
      end
    end

    private

    def set_role = @role = current_organization.roles.find(params[:id])

    def role_params
      permitted = params.expect(role: [ :name, :description, :crew_screens, { permissions: [], crew_jobs: [] } ])
      permitted[:permissions] = Array(permitted[:permissions]).compact_blank
      permitted[:crew_jobs] = crew_jobs_param if permitted.key?(:crew_jobs)
      permitted
    end

    # In the order ticked; none ticked is stored as "none", since an empty
    # list means the business type's own buttons.
    def crew_jobs_param
      jobs = Array(params.dig(:role, :crew_jobs)).compact_blank.select { |key| Crew::Jobs::KEYS.include?(key) }.uniq
      jobs.presence || %w[none]
    end

    def ensure_grantable!(role)
      raise Authorization::NotAuthorized, "You can't create a role with permissions you don't have" unless role.grantable_by?(current_membership)
    end
  end
end
