class SearchesController < ApplicationController
  def show
    @query = params[:q].to_s.strip.first(200)
    respond_to do |format|
      format.html do
        if @query.blank?
          # Before typing: the items opened lately and the ones starred (Home used to list them, ADR-060).
          items = current_organization.items.active.includes(:unit)
          @recent = items.joins(:recent_views).where(recent_views: { user_id: current_user.id }).order("recent_views.viewed_at DESC").limit(6)
          @favorites = items.joins(:favorites).where(favorites: { user_id: current_user.id }).order(:name).limit(6)
        end
        if @query.present?
          @items = current_organization.items.active.search(@query).includes(:unit, :category, photos_attachments: :blob).ordered.limit(30)
          like = "%#{ActiveRecord::Base.sanitize_sql_like(@query)}%"
          @locations = current_membership.visible_locations.active.where("name ILIKE ?", like).ordered.limit(10)
          @categories = current_organization.categories.active.where("name ILIKE ?", like).ordered.limit(10)
          # An exact scan-style match jumps straight to the record.
          resolution = Barcodes::Resolver.call(organization: current_organization, membership: current_membership, value: @query)
          @exact = resolution if resolution.found? && params[:exact] != "0"
        end
      end
      # Also the item picker's options (shared/_item_picker): untracked=1 leaves
      # out items tracked by lot or serial number, for forms that can't take them.
      format.json do
        items = @query.present? ? current_organization.items.active.search(@query) : current_organization.items.none
        items = items.where(serialized: false, track_lots: false) if params[:untracked] == "1"
        items = items.includes(:unit, :item_packs).ordered.limit(30)
        render json: { items: items.map { |i| { id: i.id, name: i.name, sku: i.sku, quantity: i.quantity_on_hand.to_s("F"), unit: i.unit_label, url: item_path(i),
                                                pack: i.order_pack && Quantity.to_api(i.order_pack.quantity), serialized: i.serialized?, track_lots: i.track_lots? } } }
      end
    end
  end
end
