module Imports
  module Sales
    # Takes a checked sales import off stock (ADR-034, ADR-068), in ImportJob: one "Used or sold" removal per item and
    # place ("Returned" when the net is negative), through Inventory::Adjustment so approvals, lots (first to expire)
    # and negative-stock rules apply. A line that can't be applied is recorded and the rest still are; applying again
    # only retries those (idempotency). Lines an earlier upload of the same file took off are skipped ("earlier").
    # The changes are made as the person who chose Take off stock.
    class Apply
      def self.call(import)
        org = import.organization
        membership = (User.find_by(id: import.option(:applied_by_id)) || import.user).membership_for(org)
        raise Authorization::NotAuthorized unless membership&.can?("data.import") && membership.can?("stock.adjust")
        lines = Lines.new(import)
        import.update!(status: "importing", started_at: import.started_at || Time.current, processed_count: lines.select(&:done?).sum { |l| l.row_ids.size })
        items = org.items.where(id: lines.map(&:item_id)).index_by(&:id)
        places = org.locations.where(id: lines.map(&:location_id)).index_by(&:id)
        lines.each do |line|
          next if line.done?
          result = lines.taken_by(line) ? "earlier" : apply_line(import, membership, items[line.item_id], places[line.location_id], line.quantity, line.key)
          record(import, line, result)
        end
        import.update!(status: "completed", completed_at: Time.current)
        failed = Lines.new(import).failed.size
        Alerts::Notifier.deliver(organization: org, users: [ membership.user ], kind: "import_export",
                                 title: failed.zero? ? "Sales taken off stock" : "Sales taken off stock, except #{failed} #{'line'.pluralize(failed)}",
                                 url_path: "/imports/#{import.id}")
        import
      rescue StandardError => e
        import.update!(status: "failed", failure: e.message.first(500))
        raise
      end

      def self.apply_line(import, membership, item, place, amount, key)
        return "That item or place is gone" if item.nil? || place.nil?
        return "Has serial numbers: update it on the item's page" if item.serialized?
        selling = amount.positive?
        lot = nil
        if item.track_lots?
          levels = item.stock_levels.where(location: place).where.not(lot_id: nil).includes(:lot)
          levels = levels.where("quantity > 0") if selling
          lot = levels.min_by { |s| [ s.lot.expires_on ? 0 : 1, s.lot.expires_on || Date.current, s.lot.number ] }&.lot
          return "No lot of it at #{place.name}" if lot.nil?
        end
        adjustment = Inventory::Adjustment.new(change: selling ? "remove" : "add", quantity: amount.abs.to_s("F"),
                                               reason: selling ? "usage" : "return", note: "Sales: #{import.filename}")
        # Not "sales:…" as the separate sales imports had: their keys stay in the ledger, and an import with the same id would replay them.
        adjustment.assign_attributes(organization: import.organization, actor: membership, item:, location: place, lot:,
                                     idempotency_key: "import:#{import.id}:sales:#{key}")
        adjustment.request_source = "web"
        return adjustment.errors.full_messages.to_sentence unless adjustment.save
        adjustment.pending_approval? ? "pending" : "applied"
      end

      # What happened to a line, kept on its rows.
      def self.record(import, line, result)
        status, action, errors = case result
        when "applied", "pending" then [ "imported", result, [] ]
        when "earlier" then [ "skipped", "earlier", [] ]
        else [ "failed", nil, [ result ] ]
        end
        ImportRow.where(id: line.row_ids).update_all([ "status = ?, action = ?, row_errors = ?::jsonb, updated_at = now()", status, action, errors.to_json ])
        import.increment!(:processed_count, line.row_ids.size)
      end
    end
  end
end
