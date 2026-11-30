module Api
  module V1
    # PUT/DELETE /api/v1/items/:item_id/minimums/:location_id: a location's own
    # minimum and reorder quantity for an item (ADR-025).
    class ReorderLevelsController < BaseController
      before_action -> { require_scope!("write") }
      before_action :set_item_and_location

      def upsert
        level = @item.reorder_levels.find_or_initialize_by(organization: current_organization, location: @location)
        created = level.new_record?
        level.update!(params.expect(minimum: [ :min_quantity, :reorder_quantity ]))
        AuditEvent.record("item.minimum_set", auditable: @item, data: { location_id: @location.id, location: @location.path_name,
                                                                        changes: level.saved_changes.slice("min_quantity", "reorder_quantity") })
        render json: { data: Serializers.reorder_level(level.reload) }, status: created ? :created : :ok
      end

      def destroy
        level = @item.reorder_levels.find_by!(location: @location)
        level.destroy!
        AuditEvent.record("item.minimum_removed", auditable: @item, data: { location_id: @location.id, location: @location.path_name })
        head :no_content
      end

      private

      def set_item_and_location
        @item = current_organization.items.active.find(params[:item_id])
        @location = current_membership.visible_locations.active.find(params[:location_id])
        authorize!("items.manage", location: @location)
      end
    end
  end
end
