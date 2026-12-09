module Api
  module V1
    class ItemsController < BaseController
      before_action -> { require_scope!("read") }, only: %i[index show]
      before_action -> { require_scope!("write"); authorize!("items.manage") }, only: %i[create update]

      def index
        scope = current_organization.items.includes(:unit, :item_barcodes, :tags, :item_packs)
        scope = params[:include_archived] == "true" ? scope : scope.active
        scope = scope.search(params[:q]) if params[:q].present?
        scope = scope.where("items.updated_at > ?", Time.zone.parse(params[:updated_since])) if params[:updated_since].present?
        records, meta = paginate(scope)
        forecasts = forecasts_for(records)
        render json: { data: records.map { |i| Serializers.item(i).merge(forecast: forecasts.call(i)) }, meta: }
      end

      def show
        item = current_organization.items.find(params[:id])
        levels = item.stock_levels.where.not(quantity: 0)
        levels = levels.where(location_id: current_membership.visible_locations.select(:id)) if current_membership.restricted_to_locations?
        minimums = item.reorder_levels.visible_to(current_membership).with_on_hand.order(:location_id)
        render json: { data: Serializers.item(item, levels: levels.to_a).merge(minimums: minimums.map { |m| Serializers.reorder_level(m) },
                                                                             forecast: forecasts_for([ item ]).call(item)) }
      end

      def create
        attrs = item_params
        location = current_membership.visible_locations.find(params[:location_id]) if params[:location_id].present?
        result = Items::Create.call(organization: current_organization, actor: current_membership, attributes: attrs,
                                    initial_quantity: params[:initial_quantity], location:, barcode: params[:barcode],
                                    idempotency_key: idempotency_key!)
        if result.success?
          body = { data: Serializers.item(result.item) }
          body[:starting_stock_request] = Serializers.adjustment_request(result.adjustment_request) if result.adjustment_request
          render json: body, status: :created
        else
          render_error(:invalid, result.item.errors.full_messages.to_sentence, status: :unprocessable_content, details: result.item.errors.to_hash)
        end
      end

      def update
        item = current_organization.items.find(params[:id])
        item.update!(item_params)
        AuditEvent.record_changes("item.updated", item)
        render json: { data: Serializers.item(item) }
      end

      private

      # Each item's forecast (ADR-078), from three queries for the page however many items are on it.
      def forecasts_for(items)
        forecast = Inventory::Forecast.new(current_organization)
        ids = items.map(&:id)
        rates = forecast.rates(ids)
        with_places = current_organization.reorder_levels.where(item_id: ids).distinct.pluck(:item_id).to_set
        ->(item) { Serializers.forecast(forecast, item, rates[item.id], place_minimums: with_places.include?(item.id)) }
      end

      def item_params
        params.expect(item: [ :name, :description, :sku, :item_type, :category_id, :unit_id, :vendor_id, :cost, :price,
                              :min_quantity, :reorder_quantity, :notes, :tag_names, { custom_field_values: {} } ])
      end
    end
  end
end
