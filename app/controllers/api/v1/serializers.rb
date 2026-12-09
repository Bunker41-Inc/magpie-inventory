module Api
  module V1
    # Plain hash serializers (stable public contract; no implicit attributes).
    module Serializers
      module_function

      def item(item, levels: nil)
        {
          id: item.id, number: item.number, code: item.code, name: item.name, sku: item.sku, description: item.description,
          item_type: item.item_type, serialized: item.serialized?, track_lots: item.track_lots?,
          unit: item.unit&.abbreviation, decimal_places: item.decimal_places,
          quantity_on_hand: Quantity.to_api(item.quantity_on_hand), min_quantity: Quantity.to_api(item.min_quantity),
          reorder_quantity: Quantity.to_api(item.reorder_quantity), price: item.price&.to_s("F"),
          category_id: item.category_id, vendor_id: item.vendor_id,
          barcodes: item.item_barcodes.map(&:value), tags: item.tags.map(&:name), custom_fields: item.custom_fields,
          packs: item.item_packs.map { |p| pack(p) },
          archived: item.archived?, updated_at: item.updated_at.iso8601(6)
        }.tap do |h|
          h[:cost] = item.cost&.to_s("F") if Current.membership&.can?("stock.view_cost")
          h[:stock] = levels.map { |l| stock_level(l) } if levels
        end
      end

      # How fast an item is used and how long it lasts (ADR-078), with the minimum its use suggests. The rate and dates are
      # null without enough history; minimum_suggestion says whether the item page suggests a change ("new": it has no
      # minimum, "low" or "high": its own is far off), null when it doesn't.
      def forecast(forecast, item, rate, place_minimums:)
        outlook = forecast.outlook(item, rate:)
        rule = forecast.rule_for(item, rate)
        suggested = forecast.suggestion(item, rate:, place_minimums:)
        {
          enough_history: outlook.known?, daily_usage: outlook.known? ? Quantity.to_api(rate.daily_rate.round(4)) : nil,
          days_left: outlook.days_left, runs_out_on: outlook.runs_out_on&.iso8601,
          used: Quantity.to_api(rate&.used || 0), uses: rate&.uses || 0,
          history_days: rate && [ rate.history_days, Inventory::Forecast::WINDOW_DAYS ].min,
          suggested_minimum: rule && Quantity.to_api(rule.minimum), suggested_reorder_quantity: rule && Quantity.to_api(rule.reorder_quantity),
          lead_time_days: rule&.lead&.days, lead_time_source: rule&.lead&.source&.to_s, minimum_suggestion: suggested&.kind
        }
      end

      # How an item comes packed (ADR-026); quantity is in the item's unit.
      def pack(pack) = { id: pack.id, name: pack.name, quantity: Quantity.to_api(pack.quantity), for_ordering: pack.for_ordering? }

      # A location's own minimum for an item (ADR-025); on_hand includes sublocations.
      def reorder_level(level)
        { item_id: level.item_id, location_id: level.location_id, min_quantity: Quantity.to_api(level.min_quantity),
          reorder_quantity: Quantity.to_api(level.reorder_quantity), on_hand: Quantity.to_api(level.on_hand),
          status: level.stock_state.to_s, updated_at: level.updated_at.iso8601(6) }
      end

      def location(location)
        { id: location.id, name: location.name, path: location.path_name, kind: location.kind, code: location.code,
          parent_id: location.parent_id, archived: location.archived?, updated_at: location.updated_at.iso8601(6) }
      end

      def stock_level(level)
        { item_id: level.item_id, location_id: level.location_id, lot_id: level.lot_id, quantity: Quantity.to_api(level.quantity),
          updated_at: level.updated_at.iso8601(6) }
      end

      def transaction(txn)
        { id: txn.id, kind: txn.kind, note: txn.note, job_reference: txn.job_reference, occurred_at: txn.occurred_at.iso8601(6), user_id: txn.user_id,
          reversal_of_id: txn.reversal_of_id,
          movements: txn.stock_movements.map do |m|
            { item_id: m.item_id, location_id: m.location_id, lot_id: m.lot_id, serial_unit_id: m.item_unit_id, reason: m.reason,
              quantity_delta: Quantity.to_api(m.quantity_delta), quantity_after: Quantity.to_api(m.quantity_after) }
          end }
      end

      def adjustment_request(request)
        { id: request.id, reference: request.reference, status: request.status, item_id: request.item_id,
          location_id: request.location_id, lot_id: request.lot_id, change: request.change, reason: request.reason,
          quantity: Quantity.to_api(request.quantity), quantity_change: Quantity.to_api(request.quantity_change),
          note: request.note, job_reference: request.job_reference, requested_by_user_id: request.requested_by_id, decided_by_user_id: request.decided_by_id,
          decided_at: request.decided_at&.iso8601(6), decision_note: request.decision_note,
          stock_transaction_id: request.stock_transaction_id, created_at: request.created_at.iso8601(6) }
      end

      # Blind counts never expose expected quantities to counters.
      def stock_count(count, membership, lines: nil)
        show_expected = !count.blind? || membership.can?("counts.approve")
        {
          id: count.id, reference: count.reference, name: count.name, status: count.status, blind: count.blind?,
          scope: count.scope, due_on: count.due_on, snapshot_at: count.snapshot_at&.iso8601(6),
          progress: { counted: count.counted_lines_count, total: count.lines_count }, can_count: count.counter?(membership)
        }.tap do |h|
          h[:lines] = lines.map { |l| count_line(l, show_expected) } if lines
        end
      end

      def count_line(line, show_expected)
        { id: line.id, item_id: line.item_id, item_name: line.item.name, location_id: line.location_id, lot_id: line.lot_id,
          counted_quantity: Quantity.to_api(line.counted_quantity), status: line.status, round: line.round,
          barcodes: line.item.item_barcodes.map(&:value), item_code: line.item.code,
          packs: line.item.item_packs.map { |p| pack(p).merge(barcodes: line.item.item_barcodes.select { |b| b.item_pack_id == p.id }.map(&:value)) } }.tap do |h|
          h[:expected_quantity] = Quantity.to_api(line.expected_quantity) if show_expected
        end
      end
    end
  end
end
