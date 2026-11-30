module Settings
  class CategoriesController < BaseController
    before_action :require_settings!
    before_action :set_record, only: %i[edit update destroy]

    def index
      @records = current_organization.categories.ordered
      @item_counts = current_organization.items.active.group(:category_id).count
    end
    def new = @record = current_organization.categories.build
    def edit; end

    def create
      @record = current_organization.categories.build(record_params)
      if @record.save
        redirect_to settings_categories_path, notice: "Added."
      else
        render :new, status: :unprocessable_content
      end
    end

    def update
      if @record.update(record_params)
        redirect_to settings_categories_path, notice: "Saved."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if @record.destroy
        redirect_to settings_categories_path, notice: "Deleted.", status: :see_other
      else
        redirect_to settings_categories_path, alert: @record.errors.full_messages.to_sentence.presence || "It's in use and can't be deleted.", status: :see_other
      end
    end

    private

    def set_record = @record = current_organization.categories.find(params[:id])
    def record_params = params.expect(category: %i[name color])
  end
end
