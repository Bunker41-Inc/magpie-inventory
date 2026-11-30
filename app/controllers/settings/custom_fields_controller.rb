module Settings
  class CustomFieldsController < BaseController
    before_action :require_settings!
    before_action :set_field, only: %i[edit update destroy restore]

    def index = @fields = current_organization.custom_field_definitions.ordered
    def new = @field = current_organization.custom_field_definitions.build
    def edit; end

    def create
      @field = current_organization.custom_field_definitions.build(field_params)
      if plan_limit_reached?
        @field.errors.add(:base, "Your plan allows #{current_organization.entitlement(:custom_fields)} custom fields")
        return render(:new, status: :unprocessable_content)
      end
      if @field.save
        AuditEvent.record("custom_field.created", auditable: @field, data: { name: @field.name, type: @field.field_type })
        redirect_to settings_custom_fields_path, notice: "Field added."
      else
        render :new, status: :unprocessable_content
      end
    end

    # The type can't change after creation (existing values would be invalid).
    def update
      if @field.update(field_params.except(:field_type))
        redirect_to settings_custom_fields_path, notice: "Saved."
      else
        render :edit, status: :unprocessable_content
      end
    end

    # Archived, not deleted: existing item values are preserved.
    def destroy
      @field.archive!
      AuditEvent.record("custom_field.archived", auditable: @field)
      redirect_to settings_custom_fields_path, notice: "Field hidden. Existing values are kept.", status: :see_other
    end

    def restore
      @field.restore!
      AuditEvent.record("custom_field.restored", auditable: @field)
      redirect_to settings_custom_fields_path, notice: "#{@field.name} shows on items again.", status: :see_other
    end

    private

    def set_field = @field = current_organization.custom_field_definitions.find(params[:id])

    def field_params
      permitted = params.expect(custom_field_definition: %i[name field_type required options_text position])
      permitted[:options] = permitted.delete(:options_text).to_s.split("\n") if permitted.key?(:options_text)
      permitted
    end

    def plan_limit_reached?
      limit = current_organization.respond_to?(:entitlement) ? current_organization.entitlement(:custom_fields) : nil
      limit && current_organization.custom_field_definitions.active.count >= limit
    end
  end
end
