module Sales
  # Takes a previewed sales import off stock (ADR-034): one "Used or sold"
  # removal per item and place ("Returned" when the net is negative), through
  # Inventory::Adjustment so approvals, lots (first to expire) and
  # negative-stock rules apply. A line that can't be applied is recorded and
  # the rest still are; applying again only retries those (idempotency).
  # Lines an earlier upload of the same file took off are skipped ("earlier").
  class Apply
    def self.call(sales_import, membership:)
      raise Authorization::NotAuthorized unless membership.can?("data.import") && membership.can?("stock.adjust")
      org = sales_import.organization
      items = org.items.where(id: sales_import.lines.map { |l| l["item_id"] }).index_by(&:id)
      places = org.locations.where(id: sales_import.lines.map { |l| l["location_id"] }).index_by(&:id)
      results = sales_import.results.dup
      sales_import.lines.each do |line|
        key = sales_import.line_key(line)
        next if results[key].in?(SalesImport::DONE)
        next results[key] = "earlier" if sales_import.taken_by(line)
        item, place = items[line["item_id"]], places[line["location_id"]]
        amount = BigDecimal(line["quantity"])
        results[key] = apply_line(sales_import, membership, item, place, amount, key)
      end
      sales_import.update!(status: "applied", applied_at: Time.current, results:)
      sales_import
    end

    def self.apply_line(sales_import, membership, item, place, amount, key)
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
                                             reason: selling ? "usage" : "return", note: "Sales: #{sales_import.filename}")
      adjustment.assign_attributes(organization: sales_import.organization, actor: membership, item:, location: place, lot:,
                                   idempotency_key: "sales:#{sales_import.id}:#{key}")
      adjustment.request_source = "web"
      return adjustment.errors.full_messages.to_sentence unless adjustment.save
      adjustment.pending_approval? ? "pending" : "applied"
    end
  end
end
