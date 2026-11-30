module Purchasing
  # Receives quantities against purchase order lines into a location.
  #
  # * One idempotency key per receipt form/scan session: retries never receive twice.
  # * PO and lines are locked, so two people receiving at once can't over-receive.
  # * Over-receiving is blocked unless the organization allows it.
  # * Package quantities convert to stock units (units_per_package).
  # * Lot-tracked items arrive in a lot (the number given, or the order's
  #   reference), with its expiry date when given; serialized items need one
  #   serial number per unit, and each unit comes into stock (ADR-030).
  class Receive
    Result = Data.define(:receipt, :replayed)
    MAX_SERIAL_LENGTH = 100

    def self.call(**) = new(**).call

    # quantities: { purchase_order_line_id => packages received }
    # lots: { line id => lot number }; lot_expiries: { line id => "YYYY-MM-DD" }
    # serials: { line id => serial numbers, an array or text with one per line }
    def initialize(po:, actor:, location:, quantities:, idempotency_key:, notes: nil, lots: {}, lot_expiries: {}, serials: {})
      @po, @actor, @location = po, actor, location
      @quantities = quantities.to_h.transform_keys(&:to_i).transform_values { |v| Quantity.parse(v.to_s) || BigDecimal(0) }.select { |_, v| v.positive? }
      @key, @notes = idempotency_key.to_s, notes
      @lots, @lot_expiries, @serials = [ lots, lot_expiries, serials ].map { |h| h.to_h.transform_keys(&:to_i) }
      @lot_for, @units_for = {}, {}
    end

    def call
      raise Authorization::NotAuthorized unless @actor.can?("purchasing.receive", location: @location)
      raise Error, "Enter how many arrived" if @quantities.empty?
      if (existing = @po.organization.receipts.find_by(idempotency_key: @key))
        return Result.new(receipt: existing, replayed: true)
      end

      receipt = nil
      ActiveRecord::Base.transaction do
        @po.lock!
        raise Error, "This order isn't ready to receive (it must be placed first)" unless @po.receivable?
        lines = @po.lines.where(id: @quantities.keys).lock.index_by(&:id)
        raise Error, "Unknown line" if lines.size != @quantities.size

        @quantities.each do |line_id, packages|
          line = lines[line_id]
          if packages > line.outstanding && !@po.organization.allow_over_receipt
            raise Error, "#{line.item.name}: only #{Quantity.format(line.outstanding, line.item, unit: false)} still expected"
          end
        end

        ledger_lines = @quantities.flat_map { |line_id, packages| ledger_lines_for(lines[line_id], packages) }
        receipt = @po.receipts.create!(organization: @po.organization, location: @location, idempotency_key: @key,
                                       received_by: @actor.user, received_at: Time.current, notes: @notes)
        result = Inventory::Ledger.post!(organization: @po.organization, actor: @actor, kind: "receipt",
                                         idempotency_key: "receipt:#{@key}", lines: ledger_lines, source: receipt,
                                         note: "#{@po.reference} · #{@po.vendor.name}")
        receipt.update!(stock_transaction: result.stock_transaction)
        @quantities.each do |line_id, packages|
          line = lines[line_id]
          receipt.lines.create!(organization: @po.organization, purchase_order_line: line, quantity: packages, lot: lot_for(line),
                                item_unit_ids: Array(@units_for[line.id]).map(&:id))
          line.update!(quantity_received: line.quantity_received + packages)
        end
        fully = @po.lines.reload.all? { |l| l.quantity_received >= l.quantity_ordered }
        @po.update!(status: fully ? "received" : "partially_received", received_at: (Time.current if fully))
        update_item_costs(lines)
      end
      AuditEvent.record("purchase_order.received", organization: @po.organization, user: @actor.user, auditable: @po, data: { receipt_id: receipt.id })
      Webhooks.publish(@po.organization, "purchase_order.status_changed", { purchase_order_id: @po.id, reference: @po.reference, status: @po.status })
      Result.new(receipt:, replayed: false)
    rescue ActiveRecord::RecordNotUnique
      Result.new(receipt: @po.organization.receipts.find_by!(idempotency_key: @key), replayed: true)
    end

    private

    def ledger_lines_for(line, packages)
      item, quantity, cost = line.item, line.stock_quantity(packages), line.unit_cost_per_stock_unit
      if item.serialized?
        units_for(line, quantity).map do |unit|
          Inventory::Ledger::Line.new(item:, location: @location, quantity: 1, reason: "receipt", unit_cost: cost, item_unit: unit)
        end
      else
        [ Inventory::Ledger::Line.new(item:, location: @location, quantity:, reason: "receipt", unit_cost: cost, lot: lot_for(line)) ]
      end
    end

    def lot_for(line)
      return nil unless line.item.track_lots?
      @lot_for[line.id] ||= begin
        item = line.item
        number = @lots[line.id].to_s.strip.presence || @po.reference
        expires_on = expiry_for(line)
        lot = item.lots.find_by("lower(number) = ?", number.downcase)
        if lot.nil?
          item.lots.create!(organization: @po.organization, number:, expires_on:)
        elsif expires_on && lot.expires_on && lot.expires_on != expires_on
          raise Error, "#{item.name}: lot #{lot.number} already expires #{lot.expires_on.to_fs(:long)}"
        else
          lot.update!(expires_on:) if expires_on && lot.expires_on.nil?
          lot
        end
      end
    end

    def expiry_for(line)
      value = @lot_expiries[line.id]
      return value if value.is_a?(Date)
      return nil if value.blank?
      Date.iso8601(value.to_s.strip)
    rescue Date::Error
      raise Error, "#{line.item.name}: enter the expiry date as a date"
    end

    # The units arriving: existing serial numbers come back into stock (a
    # rebuilt core returning from the vendor); new ones are created.
    def units_for(line, quantity)
      @units_for[line.id] ||= begin
        item = line.item
        serials = Array(@serials[line.id]).flat_map { |s| s.to_s.split(/[\n,]/) }.map(&:strip).compact_blank
        raise Error, "#{item.name}: serialized items arrive in whole units" unless quantity == quantity.round
        count = quantity.to_i
        unless serials.size == count
          raise Error, "#{item.name}: enter #{count} serial #{'number'.pluralize(count)}, one for each unit (#{serials.size} entered)"
        end
        if (repeated = serials.group_by(&:downcase).values.find { |same| same.size > 1 })
          raise Error, "#{item.name}: serial #{repeated.first} is entered twice"
        end
        if (long = serials.find { |s| s.length > MAX_SERIAL_LENGTH })
          raise Error, "#{item.name}: serial #{long.first(20)}… is longer than #{MAX_SERIAL_LENGTH} characters"
        end
        serials.map do |serial|
          unit = item.item_units.find_by("lower(serial_number) = ?", serial.downcase)
          if unit && !unit.status.in?(%w[retired lost])
            raise Error, "#{item.name}: serial #{unit.serial_number} is #{unit.in_stock? ? 'already in stock' : unit.status_label.downcase}"
          end
          unit || item.item_units.create!(organization: @po.organization, serial_number: serial, status: "retired", acquired_on: Date.current)
        end
      end
    end

    # Keep the item's cost current with the latest purchase price (per stock unit).
    def update_item_costs(lines)
      @quantities.each_key do |line_id|
        line = lines[line_id]
        line.item.update_columns(cost: line.unit_cost_per_stock_unit, updated_at: Time.current) if line.unit_cost.positive?
      end
    end
  end
end
