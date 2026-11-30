module Settings
  class TagsController < BaseController
    before_action :require_settings!

    def index
      @tags = current_organization.tags.ordered
      @counts = ItemTag.where(organization: current_organization).group(:tag_id).count
    end

    def update
      tag = current_organization.tags.find(params[:id])
      if tag.update(name: params.dig(:tag, :name))
        redirect_to settings_tags_path, notice: "Renamed.", status: :see_other
      else
        redirect_to settings_tags_path, alert: tag.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy
      current_organization.tags.find(params[:id]).destroy!
      redirect_to settings_tags_path, notice: "Tag removed from all items.", status: :see_other
    end
  end
end
