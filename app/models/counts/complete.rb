module Counts
  # Applies an approved count to live stock in ONE ledger transaction.
  #
  # Adjustments are deltas (variance at count time), never "set to counted",
  # so legitimate movements made after a line was counted are preserved.
  # Lines that need attention must be resolved first. Serialized items are
  # reconciled unit by unit from scanned serial numbers.
  class Complete
    def self.call(**) = new(**).call

    def initialize(count:, actor:, uncounted_policy: "keep", note: nil)
      @count, @actor = count, actor
      @uncounted_policy = uncounted_policy.to_s.presence_in(%w[keep zero]) || "keep"
      @note = note
    end

    def call
      raise Authorization::NotAuthorized, "You don't have permission to approve counts" unless @actor.can?("counts.approve")
      result = nil
      StockCount.transaction do
        @count.lock!
        raise InvalidTransition, "Only counts in review can be completed" unless @count.in_review?

        analysis = Analysis.for(@count)
        if (unresolved = analysis.unresolved).any?
          raise UnresolvedLines, "#{unresolved.size} #{'line'.pluralize(unresolved.size)} need a decision before completing"
        end

        lines = analysis.rows.flat_map { |row| ledger_lines(row) }
        if lines.any?
          result = Inventory::Ledger.post!(
            organization: @count.organization, actor: @actor, kind: "count", idempotency_key: "stock-count:#{@count.id}:complete",
            lines:, source: @count, note: [ "#{@count.reference} · #{@count.name}", @note.presence ].compact.join(" — ")
          )
        end

        touch_counted_levels(analysis)
        Results.record_lines!(analysis)
        @count.transition_to!(:completed, completed_at: Time.current, completed_by: @actor.user,
                                          completion_transaction: result&.stock_transaction, uncounted_policy: @uncounted_policy,
                                          **Results.attributes(analysis, @uncounted_policy))
      end
      AuditEvent.record("stock_count.completed", organization: @count.organization, user: @actor.user, auditable: @count,
                        data: { transaction_id: result&.stock_transaction&.id, uncounted_policy: @uncounted_policy })
      Alerts::Evaluator.resolve!(@count.organization, "count_review:#{@count.id}", "reviewed")
      Webhooks.publish(@count.organization, "stock_count.completed", { stock_count_id: @count.id, reference: @count.reference, transaction_id: @count.completion_transaction_id })
      Counts::Broadcaster.count_updated(@count)
      @count
    rescue Inventory::Ledger::InsufficientStock => e
      raise Error, "Applying this count would leave #{e.item.name} at #{e.location.name} below zero " \
                   "(stock changed after it was counted). Request a recount of that line."
    end

    private

    def ledger_lines(row)
      line = row.line
      delta = row.adjustment(@uncounted_policy)
      return [] if delta.zero?
      return serial_lines(row, delta) if line.item.serialized?
      [ Inventory::Ledger::Line.new(item: line.item, location: line.location, lot: line.lot, quantity: delta, reason: "count_adjustment") ]
    end

    # Units scanned during the count are "found"; in-stock units at the
    # location that weren't scanned are "missing".
    def serial_lines(row, delta)
      line = row.line
      scanned_ids = line.counted? ? line.current_entries.reorder(nil).where.not(item_unit_id: nil).distinct.pluck(:item_unit_id) : []
      if line.counted? && scanned_ids.empty?
        raise Error, "#{line.item.name} is tracked by serial number — scan the serial numbers to count it, or choose \"Keep\""
      end
      in_stock_here = line.item.item_units.in_stock.where(location: line.location).pluck(:id)
      missing = in_stock_here - scanned_ids
      found = scanned_ids - in_stock_here
      units = line.item.item_units.where(id: missing + found).index_by(&:id)
      missing.map { |id| Inventory::Ledger::Line.new(item: line.item, location: line.location, item_unit: units[id], quantity: -1, reason: "count_adjustment") } +
        found.reject { |id| units[id].in_stock? }.map { |id| Inventory::Ledger::Line.new(item: line.item, location: line.location, item_unit: units[id], quantity: 1, reason: "count_adjustment") }
    end

    def touch_counted_levels(analysis)
      counted = analysis.rows.select(&:counted?).map(&:line)
      return if counted.empty?
      now = Time.current
      counted.each_slice(500) do |slice|
        conditions = slice.map { |l| StockLevel.sanitize_sql([ "(item_id = ? AND location_id = ? AND lot_id IS NOT DISTINCT FROM ?)", l.item_id, l.location_id, l.lot_id ]) }
        StockLevel.where(organization_id: @count.organization_id).where(conditions.join(" OR ")).update_all(last_counted_at: now)
      end
    end
  end
end
