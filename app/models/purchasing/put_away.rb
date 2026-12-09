module Purchasing
  # Putting a delivery away. Received into a place like Receiving, each line is offered a one-tap move to its usual
  # place: where most of it already is, else where it was last moved to. All at once or line by line. Each move is a
  # transfer whose source is the receipt, so a line put away (and not undone, ADR-076) isn't offered again. Offered on
  # the order's page for a fortnight after the delivery, while the stock is still where it was received; only when at
  # least one line has a usual place to go or part of the delivery has been put away already (a delivery checked
  # straight onto its shelves needs nothing), and only to someone who can move stock out of there.
  class PutAway
    RECENT = 14.days

    Line = Struct.new(:receipt, :receipt_line, :item, :lot, :units, :quantity, :from, :to, keyword_init: true) do
      def id = receipt_line.id
    end

    def initialize(po:, membership:)
      @po, @membership = po, membership
      @organization = po.organization
    end

    # What's still to put away, each with its usual place when it has one. None when no line has one, unless some of
    # the delivery has been put away already: what's left then is waiting for a place to be chosen.
    def lines
      @lines ||= begin
        @started = false
        found = receipts.flat_map { |receipt| lines_of(receipt) }
        found.any?(&:to) || @started ? found : []
      end
    end

    def places = @places ||= @membership.visible_locations.active.ordered.select { |l| @membership.can?("stock.move", location: l) }

    # Moves the chosen lines (ids of receipt lines; all of them when none are named) to the places given
    # ({ line id => location id }, else each line's usual place), one transfer for each receipt, its source. Moving
    # them all leaves a line with nowhere to go where it is. Returns the ledger results.
    def move!(ids: nil, to: {}, idempotency_key:)
      places_for = lines.to_h { |line| [ line, places.find { |l| l.id == to[line.id.to_s].to_i } || line.to ] }
      chosen = ids ? lines.select { |line| ids.map(&:to_i).include?(line.id) } : lines.select { |line| places_for[line] }
      raise Inventory::Ledger::InvalidLine, "That's already been put away." if chosen.empty?
      ActiveRecord::Base.transaction do
        chosen.group_by(&:receipt).map do |receipt, group|
          ledger_lines = group.flat_map do |line|
            place = places_for[line]
            raise Inventory::Ledger::InvalidLine, "Choose where #{line.item.name} goes" unless place
            raise Inventory::Ledger::InvalidLine, "#{line.item.name} is already at #{place.name}" if place.id == line.from.id
            moves(line, place)
          end
          Inventory::Ledger.post!(organization: @organization, actor: @membership, kind: "transfer", lines: ledger_lines, source: receipt,
                                  idempotency_key: "#{idempotency_key}:#{receipt.id}:#{group.map(&:id).sort.join('-')}",
                                  note: "Put away #{@po.reference}")
        end
      end
    end

    private

    def receipts
      @po.receipts.where(received_at: RECENT.ago..).includes(:location, lines: [ :lot, { purchase_order_line: { item: :unit } } ]).order(:received_at)
         .select { |receipt| places.include?(receipt.location) }
    end

    def lines_of(receipt)
      done = put_away(receipt)
      @started ||= done.any?
      receipt.lines.filter_map do |rl|
        item = rl.purchase_order_line.item
        next if item.archived? || done.include?([ item.id, rl.lot_id ])
        units = item.serialized? ? rl.units.where(status: "in_stock", location_id: receipt.location_id).to_a : []
        here = level(item, receipt.location, rl.lot)
        quantity = item.serialized? ? BigDecimal(units.size) : [ rl.purchase_order_line.stock_quantity(rl.quantity), here ].min
        next unless quantity.positive?
        Line.new(receipt:, receipt_line: rl, item:, lot: rl.lot, units:, quantity:, from: receipt.location, to: usual_place(item, receipt.location))
      end
    end

    # The items (and lots) moved out of where the receipt went by a put-away that hasn't been undone.
    def put_away(receipt)
      StockMovement.joins(:stock_transaction)
                   .where(organization_id: @organization.id, location_id: receipt.location_id, reason: "transfer_out")
                   .where(stock_transactions: { source_type: "Receipt", source_id: receipt.id, kind: "transfer" })
                   .where.not(stock_transaction_id: StockTransaction.where(organization_id: @organization.id).where.not(reversal_of_id: nil).select(:reversal_of_id))
                   .distinct.pluck(:item_id, :lot_id).to_set
    end

    def level(item, location, lot)
      StockLevel.where(organization_id: @organization.id, item_id: item.id, location_id: location.id, lot_id: lot&.id).pick(:quantity) || BigDecimal(0)
    end

    # Where most of it already is, else where it was last moved to, among the places this person can move it to.
    def usual_place(item, from)
      allowed = places.reject { |l| l.id == from.id }.index_by(&:id)
      most = StockLevel.where(organization_id: @organization.id, item_id: item.id, location_id: allowed.keys).where("quantity > 0")
                       .group(:location_id).order(Arel.sql("SUM(quantity) DESC"), :location_id).limit(1).pick(:location_id)
      most ||= StockMovement.where(organization_id: @organization.id, item_id: item.id, reason: "transfer_in", location_id: allowed.keys)
                            .order(id: :desc).limit(1).pick(:location_id)
      allowed[most]
    end

    def moves(line, place)
      if line.item.serialized?
        line.units.flat_map do |unit|
          [ Inventory::Ledger::Line.new(item: line.item, location: line.from, quantity: -1, reason: "transfer_out", item_unit: unit),
            Inventory::Ledger::Line.new(item: line.item, location: place, quantity: 1, reason: "transfer_in", item_unit: unit) ]
        end
      else
        [ Inventory::Ledger::Line.new(item: line.item, location: line.from, quantity: -line.quantity, reason: "transfer_out", lot: line.lot),
          Inventory::Ledger::Line.new(item: line.item, location: place, quantity: line.quantity, reason: "transfer_in", lot: line.lot) ]
      end
    end
  end
end
