module Picking
  class Error < StandardError; end

  module Workflow
    module_function

    def ready!(list:, actor:)
      authorize!(actor, "picking.manage")
      raise Error, "Add at least one item" if list.lines.empty?
      list.with_lock do
        raise Error, "Only drafts can be made ready" unless list.draft?
        allocate_lots!(list)
        list.lines.reset
        list.lines.includes(:item, :location).each do |line|
          list.reservations.create!(organization: list.organization, item: line.item, location: line.location,
                                    quantity: line.quantity_requested, created_by: actor.user)
        end
        list.update!(status: "ready", readied_at: Time.current)
      end
      audit(list, actor, "ready")
      list
    end

    # Records a picked quantity: mode "set" (typed) or "add" (scan / +1).
    # Serialized lines record each unit instead (`unit:`, mode "add" or "remove").
    def pick!(list:, actor:, line:, quantity: 1, mode: "add", unit: nil)
      authorize_pick!(list, actor, line)
      list.with_lock do
        check_pickable!(list, line)
        line.lock!
        if line.item.serialized?
          pick_unit!(list, line, unit, mode.to_s)
        else
          qty = Quantity.parse(quantity.to_s) or raise Error, "Enter a number"
          new_qty = mode.to_s == "set" ? qty : line.quantity_picked + qty
          raise Error, "#{line.item.name}: only #{Quantity.format(line.quantity_requested, line.item)} requested" if new_qty > line.quantity_requested
          raise Error, "Quantity can't be negative" if new_qty.negative?
          check_lot_stock!(list, line, new_qty, line.lot) if line.item.track_lots?
          line.update!(quantity_picked: new_qty)
        end
        list.update!(status: "picking", started_at: list.started_at || Time.current) if list.ready?
      end
      line
    end

    # Picks a lot-tracked line from a different lot: the one on the shelf
    # rather than the one suggested. Anything already picked moves with it.
    def choose_lot!(list:, actor:, line:, lot:)
      authorize_pick!(list, actor, line)
      list.with_lock do
        check_pickable!(list, line)
        line.lock!
        raise Error, "#{line.item.name} isn't tracked by lot" unless line.item.track_lots?
        raise Error, "Choose a lot of #{line.item.name}" unless lot && lot.item_id == line.item_id && lot.organization_id == list.organization_id
        raise Error, "Lot #{lot.number} expired #{lot.expires_on.to_fs(:long)}" if lot.expired?
        check_lot_stock!(list, line, line.quantity_picked, lot)
        line.update!(lot:)
      end
      line
    end

    def complete!(list:, actor:, shortage_reason: nil)
      authorize!(actor, "picking.perform")
      result = nil
      list.with_lock do
        raise Error, "Only lists being picked can be completed" unless list.ready? || list.picking?
        picked = list.lines.includes(:item, :location, :lot, :units).select { |l| l.quantity_picked.positive? }
        raise Error, "Nothing has been picked yet" if picked.empty?
        result = Inventory::Ledger.post!(organization: list.organization, actor:, kind: list.outcome == "move" ? "transfer" : "pick",
                                         idempotency_key: "pick-list:#{list.id}:complete", lines: picked.flat_map { |line| ledger_lines(list, line) },
                                         source: list, job_reference: list.job_reference, note: "#{list.reference} · #{list.name}")
        list.lines.select(&:short?).each { |l| l.update!(shortage_reason: l.shortage_reason.presence || shortage_reason.presence || "Not enough found") }
        list.reservations.active.update_all(status: "fulfilled", updated_at: Time.current)
        list.update!(status: "completed", completed_at: Time.current, completion_transaction: result.stock_transaction)
      end
      audit(list, actor, "completed")
      list
    rescue Inventory::Ledger::InsufficientStock => e
      raise Error, "#{e.message}. Adjust the picked quantity or recount that location."
    rescue Inventory::Ledger::Error => e
      raise Error, e.message
    end

    def cancel!(list:, actor:)
      authorize!(actor, "picking.manage")
      list.with_lock do
        raise Error, "Completed lists can't be cancelled" unless list.open?
        list.reservations.active.update_all(status: "released", updated_at: Time.current)
        list.update!(status: "cancelled", cancelled_at: Time.current)
      end
      audit(list, actor, "cancelled")
      list
    end

    # Lot-tracked lines without a lot are split by lot, first to expire first
    # (FEFO), skipping expired lots and what other open lists will take. A
    # shortfall stays on the last lot and shows as short when picked. With no
    # lot in stock the line keeps none, and the picker chooses one.
    def allocate_lots!(list)
      taken = Hash.new(0)
      list.lines.includes(:item, :location).select { |l| l.item.track_lots? && l.lot_id.nil? }.each do |line|
        remaining = line.quantity_requested
        parts = []
        Lots.available(item: line.item, location: line.location, except_list: list).each do |lot, available|
          break unless remaining.positive?
          take = [ available - taken[[ lot.id, line.location_id ]], remaining ].min
          next unless take.positive?
          parts << [ lot, take ]
          taken[[ lot.id, line.location_id ]] += take
          remaining -= take
        end
        next if parts.empty?
        parts.last[1] += remaining
        (lot, quantity), *rest = parts
        line.update!(lot:, quantity_requested: quantity)
        rest.each { |l, q| list.lines.create!(item: line.item, location: line.location, lot: l, quantity_requested: q, position: line.position) }
      end
    end

    def pick_unit!(list, line, unit, mode)
      item = line.item
      raise Error, "Pick each #{item.name} by its serial number: scan it or choose it from the list" if mode == "set" || unit.nil?
      raise Error, "#{unit.serial_number} is a #{unit.item.name}, not #{item.name}" unless unit.item_id == item.id
      if mode == "remove"
        line.picked_units.where(item_unit: unit).delete_all
      else
        raise Error, "#{unit.serial_number} is already picked" if line.picked_units.exists?(item_unit: unit)
        unit.reload
        unless unit.in_stock? && unit.location_id == line.location_id
          raise Error, unit.in_stock? ? "#{unit.serial_number} is at #{unit.location.name}, not #{line.location.name}" : "#{unit.serial_number} is #{unit.status_label.downcase}"
        end
        if (other = PickListLineUnit.joins(pick_list_line: :pick_list).where(item_unit_id: unit.id, pick_lists: { status: %w[ready picking] })
                                    .where.not(pick_lists: { id: list.id }).first)
          raise Error, "#{unit.serial_number} is already picked on #{other.pick_list_line.pick_list.reference}"
        end
        raise Error, "#{item.name}: only #{Quantity.format(line.quantity_requested, item)} requested" if line.picked_units.count + 1 > line.quantity_requested
        line.picked_units.create!(item_unit: unit)
      end
      line.update!(quantity_picked: line.picked_units.count)
    end

    # What's picked from a lot across the list can't be more than is in it.
    def check_lot_stock!(list, line, quantity, lot)
      raise Error, "Choose which lot of #{line.item.name} you're picking" if lot.nil? && quantity.positive?
      return unless lot && quantity.positive?
      others = list.lines.where(lot:, location_id: line.location_id).where.not(id: line.id).sum(:quantity_picked)
      on_hand = StockLevel.where(organization_id: list.organization_id, item_id: line.item_id, location_id: line.location_id, lot_id: lot.id).pick(:quantity) || 0
      available = [ on_hand - others, 0 ].max
      return if quantity <= available
      raise Error, "#{line.item.name}: only #{Quantity.format(available, line.item)} left in lot #{lot.number} at #{line.location.name}"
    end

    def ledger_lines(list, line)
      raise Error, "Choose which lot of #{line.item.name} was picked" if line.item.track_lots? && line.lot.nil?
      units = line.item.serialized? ? line.units.to_a : [ nil ]
      quantity = line.item.serialized? ? BigDecimal(1) : line.quantity_picked
      units.flat_map do |unit|
        attrs = { item: line.item, lot: line.lot, item_unit: unit }
        if list.outcome == "move"
          [ Inventory::Ledger::Line.new(**attrs, location: line.location, quantity: -quantity, reason: "transfer_out"),
            Inventory::Ledger::Line.new(**attrs, location: list.destination_location, quantity:, reason: "transfer_in") ]
        else
          [ Inventory::Ledger::Line.new(**attrs, location: line.location, quantity: -quantity, reason: "pick") ]
        end
      end
    end

    def check_pickable!(list, line)
      raise Error, "This pick list isn't ready for picking" unless list.ready? || list.picking?
      raise Error, "That line belongs to another pick list" unless line.pick_list_id == list.id
    end

    def authorize_pick!(list, actor, line)
      raise Authorization::NotAuthorized unless actor.can?("picking.perform", location: line.location)
      raise Authorization::NotAuthorized, "This pick list is assigned to someone else" if list.assigned_to_id && list.assigned_to_id != actor.user_id && !actor.can?("picking.manage")
    end

    def authorize!(actor, permission)
      raise Authorization::NotAuthorized unless actor&.can?(permission)
    end

    def audit(list, actor, verb)
      AuditEvent.record("pick_list.#{verb}", organization: list.organization, user: actor.user, auditable: list)
    end
  end
end
