module Api
  module V1
    class LocationsController < BaseController
      before_action -> { require_scope!("read") }

      def index
        scope = current_membership.visible_locations
        scope = scope.active unless params[:include_archived] == "true"
        scope = scope.where("locations.updated_at > ?", Time.zone.parse(params[:updated_since])) if params[:updated_since].present?
        records, meta = paginate(scope)
        render json: { data: records.map { |l| Serializers.location(l) }, meta: }
      end
    end
  end
end
