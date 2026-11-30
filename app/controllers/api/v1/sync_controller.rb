module Api
  module V1
    # Offline synchronization. See docs/ARCHITECTURE.md §Offline.
    #
    #   GET  /api/v1/sync/snapshot?count_id=…   everything needed to count offline
    #   GET  /api/v1/sync/changes?since=…       items/locations/counts changed since a cursor, plus tombstones
    #   POST /api/v1/sync/mutations             ordered, idempotent batch of offline operations
    class SyncController < BaseController
      before_action -> { require_scope!("sync") }
      CURSOR_OVERLAP = 5.seconds # clients dedupe by id + updated_at

      def snapshot
        count = current_organization.stock_counts.find(params.require(:count_id))
        raise Authorization::NotAuthorized, "You're not counting this count" unless count.counter?(current_membership)
        lines = count.lines.includes(item: %i[item_barcodes unit item_packs])
        lines = lines.where(location_id: current_membership.visible_locations.select(:id)) if current_membership.restricted_to_locations?
        location_ids = lines.map(&:location_id).uniq
        render json: {
          cursor: Inventory::Clock.now.iso8601(6),
          count: Serializers.stock_count(count, current_membership, lines: lines.to_a),
          locations: current_membership.visible_locations.where(id: location_ids).map { |l| Serializers.location(l) },
          permissions: current_membership.role.permissions
        }
      end

      def changes
        since = parse_since
        cursor = Inventory::Clock.now
        window = since - CURSOR_OVERLAP
        items = current_organization.items.includes(:unit, :item_barcodes, :tags, :item_packs).where("items.updated_at > ?", window).order(:updated_at).limit(1000)
        locations = current_membership.visible_locations.where("locations.updated_at > ?", window).limit(1000)
        counts = current_organization.stock_counts.where("updated_at > ?", window).limit(200)
        render json: {
          cursor: cursor.iso8601(6), truncated: items.size == 1000,
          items: items.map { |i| Serializers.item(i) },
          locations: locations.map { |l| Serializers.location(l) },
          stock_counts: counts.map { |c| { id: c.id, status: c.status, updated_at: c.updated_at.iso8601(6) } },
          tombstones: current_organization.sync_tombstones.where("created_at > ?", window).map { |t| { type: t.record_type, id: t.record_id } },
          membership: { active: current_membership.active?, permissions: current_membership.role.permissions,
                        restricted_location_ids: current_membership.allowed_location_ids }
        }
      end

      def mutations
        results = Sync::Mutations.call(organization: current_organization, membership: current_membership, api_token:,
                                       mutations: params.require(:mutations), sent_at: params[:sent_at])
        render json: { results: }
      end

      private

      def parse_since
        params[:since].present? ? Time.zone.parse(params[:since]) || raise(ArgumentError) : Time.zone.at(0)
      rescue ArgumentError
        raise ActionController::ParameterMissing, :since
      end
    end
  end
end
