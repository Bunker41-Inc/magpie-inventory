module Settings
  class UnitsController < BaseController
    before_action :require_settings!
    before_action :set_record, only: %i[edit update destroy]

    def index
      @records = current_organization.units.ordered
      @item_counts = current_organization.items.group(:unit_id).count
    end
    def new = @record = current_organization.units.build
    def edit; end

    def create
      @record = current_organization.units.build(record_params)
      if @record.save
        redirect_to settings_units_path, notice: "Added."
      else
        render :new, status: :unprocessable_content
      end
    end

    def update
      if @record.update(record_params)
        redirect_to settings_units_path, notice: "Saved."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if @record.destroy
        redirect_to settings_units_path, notice: "Deleted.", status: :see_other
      else
        redirect_to settings_units_path, alert: @record.errors.full_messages.to_sentence.presence || "It's in use and can't be deleted.", status: :see_other
      end
    end

    private

    def set_record = @record = current_organization.units.find(params[:id])
    def record_params = params.expect(unit: %i[name abbreviation decimal_places])
  end
end
