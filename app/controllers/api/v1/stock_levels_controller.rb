module Api
  module V1
    class StockLevelsController < BaseController
      before_action -> { require_scope!("read") }

      def index
        scope = current_organization.stock_levels.where(location_id: current_membership.visible_locations.select(:id))
        scope = scope.where(item_id: params[:item_id]) if params[:item_id].present?
        scope = scope.where(location_id: Location.subtree_of(params[:location_id].to_i).select(:id)) if params[:location_id].present?
        scope = scope.where.not(quantity: 0) unless params[:include_zero] == "true"
        records, meta = paginate(scope)
        render json: { data: records.map { |l| Serializers.stock_level(l) }, meta: }
      end
    end
  end
end
