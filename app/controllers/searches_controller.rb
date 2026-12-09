class SearchesController < ApplicationController
  RESULTS = 30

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
          # How many match, the best first, and where most of each is (ADR-073).
          @search = Items::Search.new(current_organization.items.active, @query, membership: current_membership)
          @count = @search.count
          @items = @search.ranked.includes(:unit, :category, photos_attachments: :blob).limit(RESULTS).to_a
          @places = Items::MainPlaces.for(@items, membership: current_membership)
          @suggestions = @search.suggestions if @count.zero?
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
      # What a misspelling was corrected to (corrected), and with no matches the nearest names (suggested), come too.
      format.json do
        scope = current_organization.items.active
        scope = scope.where(serialized: false, track_lots: false) if params[:untracked] == "1"
        search = Items::Search.new(scope, @query, membership: current_membership)
        items = search.ranked.includes(:unit, :item_packs).limit(RESULTS).to_a
        suggested = items.empty? && search.suggestions.any?
        items = search.suggestions.tap { |list| ActiveRecord::Associations::Preloader.new(records: list, associations: %i[unit item_packs]).call } if suggested
        render json: { corrected: search.corrected_query, suggested:,
                       items: items.map { |i| { id: i.id, name: i.name, sku: i.sku, quantity: i.quantity_on_hand.to_s("F"), unit: i.unit_label, url: item_path(i),
                                                pack: i.order_pack && Quantity.to_api(i.order_pack.quantity), serialized: i.serialized?, track_lots: i.track_lots? } } }
      end
    end
  end
end
