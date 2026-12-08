module Api
  module V1
    # POST /api/v1/adjustments and /api/v1/transfers. Requires an
    # Idempotency-Key header; retries with the same key return the same result.
    # When the organization requires approval for this member, an adjustment is
    # recorded as a request instead: 202 Accepted with `approval_request`.
    class StockOperationsController < BaseController
      before_action -> { require_scope!("stock") }

      def adjust
        item = current_organization.items.find(params.require(:item_id))
        adjustment = Inventory::Adjustment.new(params.permit(:change, :quantity, :reason, :note, :expected_quantity, :lot_number, :job_reference).to_h)
        adjustment.organization = current_organization
        adjustment.actor = current_membership
        adjustment.item = item
        adjustment.location = current_membership.visible_locations.find(params.require(:location_id))
        adjustment.lot = item.lots.find(params[:lot_id]) if params[:lot_id].present?
        adjustment.unit_ids = params[:serial_unit_ids]
        adjustment.idempotency_key = idempotency_key!
        adjustment.request_source = "api"
        respond_with_operation(adjustment)
      end

      def transfer
        item = current_organization.items.find(params.require(:item_id))
        transfer = Inventory::Transfer.new(params.permit(:quantity, :note).to_h)
        transfer.organization = current_organization
        transfer.actor = current_membership
        transfer.item = item
        transfer.from_location = current_membership.visible_locations.find(params.require(:from_location_id))
        transfer.to_location = current_membership.visible_locations.find(params.require(:to_location_id))
        transfer.lot = item.lots.find(params[:lot_id]) if params[:lot_id].present?
        transfer.unit_ids = params[:serial_unit_ids]
        transfer.idempotency_key = idempotency_key!
        respond_with_operation(transfer)
      end

      private

      def respond_with_operation(operation)
        if operation.save && operation.respond_to?(:pending_approval?) && operation.pending_approval?
          render json: { data: nil, changed: false, replayed: operation.request_replayed,
                         approval_request: Serializers.adjustment_request(operation.request) },
                 status: operation.request_replayed ? :ok : :accepted
        elsif operation.errors.none? && operation.result
          txn = operation.result.stock_transaction
          render json: { data: txn ? Serializers.transaction(txn) : nil, replayed: operation.result.replayed?, changed: !operation.result.noop? },
                 status: operation.result.replayed? ? :ok : :created
        else
          render_error(:invalid, operation.errors.full_messages.to_sentence, status: :unprocessable_content, details: operation.errors.to_hash)
        end
      end
    end
  end
end
