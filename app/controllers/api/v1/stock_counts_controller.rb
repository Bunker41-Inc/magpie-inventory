module Api
  module V1
    class StockCountsController < BaseController
      before_action -> { require_scope!("counts") }
      # An entry that can't be recorded as sent ("Enter a number"), rather than a server error.
      rescue_from ArgumentError, with: ->(e) { render_error(:invalid, e.message, status: :unprocessable_content) }
      # Send the entry again with lot_number: an existing lot, or a new one (with lot_expires_on).
      rescue_from Counts::LotNeeded do |e|
        render_error(:lot_needed, e.message, status: :unprocessable_content,
                     details: { item_id: e.item.id, location_id: e.location.id, lots: e.item.lots.ordered_fefo.limit(30).pluck(:number) })
      end

      def index
        counts = current_organization.stock_counts.active.order(:created_at).select { |c| c.counter?(current_membership) || current_membership.can?("counts.approve") }
        render json: { data: counts.map { |c| Serializers.stock_count(c, current_membership) } }
      end

      def show
        count = find_count
        lines = count.lines.includes(item: %i[item_barcodes item_packs])
        lines = lines.where(location_id: current_membership.visible_locations.select(:id)) if current_membership.restricted_to_locations?
        render json: { data: Serializers.stock_count(count, current_membership, lines: lines.to_a) }
      end

      def entries
        count = find_count
        result = Counts::RecordEntry.call(
          count:, actor: current_membership, client_uuid: params.require(:client_uuid),
          quantity: params[:quantity].presence || 1, mode: params[:mode].presence || "add",
          line: (count.lines.find(params[:line_id]) if params[:line_id].present?),
          item: (current_organization.items.find(params[:item_id]) if params[:item_id].present?),
          location: (current_membership.visible_locations.find(params[:location_id]) if params[:location_id].present?),
          code: params[:code], symbology: params[:symbology], source: params[:source].presence || "manual",
          recorded_at: params[:recorded_at], sent_at: params[:sent_at], device_id: api_token.device_id,
          packs: (params[:packs].to_unsafe_h if params[:packs].respond_to?(:to_unsafe_h)),
          lot_number: params[:lot_number], lot_expires_on: params[:lot_expires_on]
        )
        show_expected = !count.blind? || current_membership.can?("counts.approve")
        render json: { status: result.status, message: result.message, replayed: result.replayed,
                       line: result.line && Serializers.count_line(result.line.reload, show_expected) }.compact
      end

      private

      def find_count = current_organization.stock_counts.find(params[:id])
    end
  end
end
