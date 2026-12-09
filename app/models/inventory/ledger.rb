module Inventory
  # The single writer of stock. Every quantity change in the system — manual
  # adjustments, transfers, receipts, count reconciliation, checkouts,
  # imports, offline sync — is posted here so that:
  #
  #   1. permissions are verified for every affected location,
  #   2. items, locations, lots and serial units are validated,
  #   3. quantity precision and negative-stock policy are enforced,
  #   4. a transaction + append-only movements record who/what/why,
  #   5. balances (stock_levels, items.quantity_on_hand, serial unit state) are
  #      updated atomically under row locks taken in a deterministic order,
  #   6. retries with the same idempotency key never apply twice.
  #
  # Usage:
  #
  #   Inventory::Ledger.post!(
  #     organization:, actor: membership, kind: "adjustment", idempotency_key: key,
  #     lines: [ Inventory::Ledger::Line.new(item:, location:, quantity: 5, reason: "receipt") ]
  #   )
  class Ledger
    class Error < StandardError; end
    class InvalidLine < Error; end
    class IdempotencyConflict < Error; end

    class InsufficientStock < Error
      attr_reader :item, :location, :available, :requested

      def initialize(item:, location:, available:, requested:)
        @item, @location, @available, @requested = item, location, available, requested
        super("Not enough #{item.name} at #{location.name}: #{Quantity.format(available, item)} available, #{Quantity.format(requested, item)} requested")
      end
    end

    # Raised when a client says "I saw quantity X" and the live quantity differs.
    class StaleQuantity < Error
      attr_reader :item, :location, :expected, :current

      def initialize(item:, location:, expected:, current:)
        @item, @location, @expected, @current = item, location, expected, current
        super("#{item.name} at #{location.name} changed to #{Quantity.format(current, item)} since you last looked (you saw #{Quantity.format(expected, item)})")
      end
    end

    # "pick" transactions (pick lists, removed in ADR-071) stay in history, labelled by StockTransaction; none are new.
    KINDS = %w[adjustment transfer receipt count checkout return import reversal].freeze
    # A work order or RO number the stock went to (ADR-064): free text, kept on the transaction.
    JOB_REFERENCE_LENGTH = 60
    REASONS = (StockMovement::REASON_LABELS.keys - StockMovement::HISTORY_REASONS).freeze

    PERMISSIONS = {
      "adjustment" => "stock.adjust", "transfer" => "stock.move", "receipt" => "purchasing.receive",
      "count" => "counts.approve", "checkout" => "checkouts.manage", "return" => "checkouts.manage",
      "import" => "data.import", "reversal" => "stock.approve_adjustments"
    }.freeze

    # Reasons allowed on archived items/locations (cleanup and audit only).
    ARCHIVED_ALLOWED_REASONS = %w[correction count_adjustment reversal transfer_out].freeze

    # Serial unit status after it leaves a location, by reason.
    UNIT_STATUS_ON_REMOVAL = Hash.new("retired").merge(
      "checkout" => "checked_out", "loss" => "lost", "count_adjustment" => "lost", "transfer_out" => "transit"
    ).freeze

    # mode :delta → quantity is a signed change; mode :set → quantity is the new absolute balance.
    Line = Struct.new(:item, :location, :quantity, :reason, :lot, :item_unit, :unit_cost, :mode, :expected_quantity,
                      keyword_init: true) do
      def key = [ item.id, location.id, lot&.id ]
      def set? = mode.to_s == "set"
    end

    Result = Data.define(:stock_transaction, :replayed) do
      def noop? = stock_transaction.nil?
      def replayed? = replayed
      def movements = stock_transaction ? stock_transaction.stock_movements.to_a : []
    end

    def self.post!(**) = new(**).post!

    attr_reader :organization, :actor, :kind, :idempotency_key, :lines

    # `permission:` replaces the kind's own permission, for Undo (ADR-076): the person who made a change takes it back
    # with the permission the change needed, not stock.approve_adjustments.
    def initialize(organization:, actor:, kind:, idempotency_key:, lines:, note: nil, job_reference: nil, source: nil,
                   occurred_at: nil, reversal_of: nil, metadata: {}, permission: nil)
      @organization = organization
      @actor = actor
      @kind = kind.to_s
      @idempotency_key = idempotency_key.to_s
      @lines = (lines.is_a?(Array) ? lines : [ lines ]).map { |l| l.is_a?(Line) ? l : Line.new(**l) }
      @note = note.to_s.strip.presence&.first(2000)
      @job_reference = job_reference.to_s.squish.presence
      @source = source
      @occurred_at = occurred_at
      @reversal_of = reversal_of
      @metadata = metadata.presence || Current.request_metadata
      @permission = permission
    end

    def post!
      validate!
      authorize!

      if (existing = find_existing)
        return replay(existing)
      end

      # write! rolls back (returning nil) when a "set" turns out to change nothing.
      result = ActiveRecord::Base.transaction(requires_new: true) { write! } ||
               Result.new(stock_transaction: nil, replayed: false)
      notify(result) unless result.noop?
      result
    rescue ActiveRecord::RecordNotUnique => e
      raise unless e.message.include?("index_stock_transactions_idempotency")
      replay(find_existing || raise)
    end

    def fingerprint
      payload = [
        kind, @job_reference, @source&.class&.name, @source&.id, @reversal_of&.id,
        lines.map { |l| [ l.item.id, l.location.id, l.lot&.id, l.item_unit&.id, decimal(l.quantity).to_s("F"), l.reason.to_s, l.mode.to_s ] }
      ]
      OpenSSL::Digest::SHA256.hexdigest(payload.to_json)
    end

    private

    # ---- validation ---------------------------------------------------------

    def validate!
      raise ArgumentError, "organization required" unless organization
      raise InvalidLine, "Unknown transaction kind #{kind.inspect}" unless KINDS.include?(kind)
      raise InvalidLine, "An idempotency key is required" if idempotency_key.blank? || idempotency_key.length > 200
      raise InvalidLine, "Nothing to record" if lines.empty?
      raise InvalidLine, "Too many lines (max 10,000)" if lines.size > 10_000
      raise InvalidLine, "Job reference is too long (#{JOB_REFERENCE_LENGTH} characters at most)" if @job_reference.to_s.length > JOB_REFERENCE_LENGTH
      raise InvalidLine, "Source belongs to another organization" if @source.respond_to?(:organization_id) && @source.organization_id != organization.id

      set_keys = lines.select(&:set?).map(&:key)
      raise InvalidLine, "Each item and location can only be set once per update" if set_keys.uniq.size != set_keys.size

      lines.each { |line| validate_line!(line) }
    end

    def validate_line!(line)
      item, location, lot, unit = line.item, line.location, line.lot, line.item_unit
      raise InvalidLine, "Item is required" unless item.is_a?(Item) && item.persisted?
      raise InvalidLine, "Location is required" unless location.is_a?(Location) && location.persisted?
      unless item.organization_id == organization.id && location.organization_id == organization.id
        raise InvalidLine, "Item or location not found"
      end
      raise InvalidLine, "Unknown reason #{line.reason.inspect}" unless REASONS.include?(line.reason.to_s)
      raise InvalidLine, "Quantity is required" if line.quantity.nil?

      quantity = decimal(line.quantity)
      line.quantity = quantity
      if line.set?
        raise InvalidLine, "Quantity can't be negative" if quantity.negative?
      elsif quantity.zero?
        raise InvalidLine, "Quantity must not be zero"
      end
      unless quantity.round(item.decimal_places) == quantity
        raise InvalidLine, item.decimal_places.zero? ?
          "#{item.name} is counted in whole numbers" :
          "#{item.name} allows up to #{item.decimal_places} decimal places"
      end

      if (item.archived? || location.archived?) && !ARCHIVED_ALLOWED_REASONS.include?(line.reason.to_s)
        raise InvalidLine, "#{item.archived? ? item.name : location.name} is archived"
      end

      if item.track_lots?
        raise InvalidLine, "Choose a lot for #{item.name}" unless lot
        raise InvalidLine, "Lot doesn't belong to #{item.name}" unless lot.item_id == item.id && lot.organization_id == organization.id
      elsif lot
        raise InvalidLine, "#{item.name} doesn't track lots"
      end

      if item.serialized?
        raise InvalidLine, "Choose a serial number for #{item.name}" unless unit
        raise InvalidLine, "Serial number doesn't belong to #{item.name}" unless unit.item_id == item.id && unit.organization_id == organization.id
        raise InvalidLine, "Serialized items move one unit at a time" if line.set? || quantity.abs != 1
      elsif unit
        raise InvalidLine, "#{item.name} isn't serialized"
      end
    end

    def authorize!
      permission = @permission || PERMISSIONS.fetch(kind)
      unless actor.is_a?(Membership) && actor.organization_id == organization.id
        raise Authorization::NotAuthorized, "Not a member of this organization"
      end
      lines.map(&:location).uniq.each do |location|
        raise Authorization::NotAuthorized, "You don't have permission to change stock at #{location.name}" unless actor.can?(permission, location:)
      end
    end

    # ---- idempotency ----------------------------------------------------------

    def find_existing
      StockTransaction.find_by(organization_id: organization.id, idempotency_key:)
    end

    def replay(existing)
      if existing.request_fingerprint != fingerprint
        raise IdempotencyConflict, "This request was already submitted with different details"
      end
      Result.new(stock_transaction: existing, replayed: true)
    end

    # ---- write path -----------------------------------------------------------

    def write!
      # Inserting the transaction first claims the idempotency key: a concurrent
      # duplicate blocks on the unique index and fails once we commit.
      txn = StockTransaction.create!(
        organization:, kind:, idempotency_key:, request_fingerprint: fingerprint, user: actor.user,
        note: @note, job_reference: @job_reference, source: @source, reversal_of: @reversal_of,
        metadata: @metadata, occurred_at: @occurred_at || Time.current, created_at: Time.current
      )

      levels = lock_levels!
      units = lock_units!
      now = Clock.now # after locks: orders this movement unambiguously against count snapshots

      movements = build_movements(levels, units, now)
      if movements.empty?
        raise ActiveRecord::Rollback
      end

      StockMovement.insert_all!(movements.map { |m| m.merge(organization_id: organization.id, stock_transaction_id: txn.id, created_at: now) })
      persist_levels!(levels, now)
      carry_count_dates!(levels, movements)
      persist_item_totals!(movements)
      persist_units!(units, now)

      Result.new(stock_transaction: txn, replayed: false)
    end

    def lock_levels!
      keys = lines.map(&:key).uniq.sort_by { |item_id, location_id, lot_id| [ item_id, location_id, lot_id || 0 ] }
      now = Time.current
      StockLevel.insert_all(
        keys.map { |item_id, location_id, lot_id| { organization_id: organization.id, item_id:, location_id:, lot_id:, quantity: 0, created_at: now, updated_at: now } },
        unique_by: :index_stock_levels_uniqueness
      )
      placeholders = ([ "(?, ?, ?)" ] * keys.size).join(", ")
      values = keys.flat_map { |i, l, lot| [ i.to_i, l.to_i, lot.to_i ] }
      rows = StockLevel.where(organization_id: organization.id)
                       .where("(item_id, location_id, COALESCE(lot_id, 0)) IN (#{placeholders})", *values)
                       .order(:item_id, :location_id, Arel.sql("lot_id NULLS FIRST"))
                       .lock("FOR UPDATE")
                       .pluck(:id, :item_id, :location_id, :lot_id, :quantity, :last_counted_at)
      rows.to_h { |id, i, l, lot, qty, counted| [ [ i, l, lot ], { id:, quantity: qty, original: qty, last_counted_at: counted } ] }
    end

    def lock_units!
      ids = lines.filter_map { |l| l.item_unit&.id }.uniq.sort
      return {} if ids.empty?
      ItemUnit.where(organization_id: organization.id, id: ids).order(:id).lock("FOR UPDATE").to_a.index_by(&:id)
              .transform_values { |u| { record: u, status: u.status, location_id: u.location_id, original: [ u.status, u.location_id ] } }
    end

    def build_movements(levels, units, now)
      lines.filter_map do |line|
        level = levels.fetch(line.key)
        current = level[:quantity]

        if line.expected_quantity && decimal(line.expected_quantity) != current
          raise StaleQuantity.new(item: line.item, location: line.location, expected: decimal(line.expected_quantity), current:)
        end

        delta = line.set? ? line.quantity - current : line.quantity
        next nil if delta.zero?

        apply_unit_change!(line, units, delta) if line.item_unit

        after = current + delta
        if after.negative? && delta.negative? && !organization.allow_negative_stock
          raise InsufficientStock.new(item: line.item, location: line.location, available: current, requested: -delta)
        end
        level[:quantity] = after

        {
          item_id: line.item.id, location_id: line.location.id, lot_id: line.lot&.id, item_unit_id: line.item_unit&.id,
          reason: line.reason.to_s, quantity_delta: delta, quantity_after: after,
          unit_cost: line.unit_cost.nil? ? line.item.cost : decimal(line.unit_cost)
        }
      end.tap { verify_units_settled!(units) }
    end

    def apply_unit_change!(line, units, delta)
      state = units.fetch(line.item_unit.id)
      if delta.negative?
        unless state[:status] == "in_stock" && state[:location_id] == line.location.id
          raise InvalidLine, "Serial #{line.item_unit.serial_number} isn't at #{line.location.name}"
        end
        state[:status] = UNIT_STATUS_ON_REMOVAL[line.reason.to_s]
        state[:location_id] = nil
      else
        if state[:status] == "in_stock"
          raise InvalidLine, "Serial #{line.item_unit.serial_number} is already in stock"
        end
        state[:status] = "in_stock"
        state[:location_id] = line.location.id
      end
    end

    def verify_units_settled!(units)
      units.each_value do |state|
        raise InvalidLine, "Serial #{state[:record].serial_number} was moved out but not moved in" if state[:status] == "transit"
      end
    end

    def persist_levels!(levels, now)
      levels.each_value do |level|
        next if level[:quantity] == level[:original]
        StockLevel.where(id: level[:id]).update_all(quantity: level[:quantity], last_movement_at: now, updated_at: now)
      end
    end

    # Stock moved into a place that held none was counted where it came from, so it
    # keeps that date. Otherwise moving freshly counted stock to a new shelf made the
    # item "never counted" on the dashboard (Counts::Freshness goes by the least
    # recently counted place). A move is an item leaving one place and arriving at
    # another in the same posting; an uncounted source passes nothing on.
    def carry_count_dates!(levels, movements)
      movements.group_by { |m| [ m[:item_id], m[:lot_id] ] }.each_value do |moves|
        outs, ins = moves.partition { |m| m[:quantity_delta].negative? }
        next if outs.empty? || ins.empty?
        dates = outs.map { |m| levels.fetch([ m[:item_id], m[:location_id], m[:lot_id] ])[:last_counted_at] }
        next if dates.any?(&:nil?)
        ins.each do |m|
          level = levels.fetch([ m[:item_id], m[:location_id], m[:lot_id] ])
          next unless level[:original] <= 0 && level[:last_counted_at].nil?
          StockLevel.where(id: level[:id]).update_all(last_counted_at: dates.min)
        end
      end
    end

    def persist_item_totals!(movements)
      movements.group_by { |m| m[:item_id] }.sort_by(&:first).each do |item_id, item_movements|
        total = item_movements.sum { |m| m[:quantity_delta] }
        next if total.zero?
        Item.where(organization_id: organization.id, id: item_id)
            .update_all([ "quantity_on_hand = quantity_on_hand + ?, updated_at = ?", total, Time.current ])
      end
    end

    def persist_units!(units, now)
      units.each_value do |state|
        next if [ state[:status], state[:location_id] ] == state[:original]
        ItemUnit.where(id: state[:record].id).update_all(status: state[:status], location_id: state[:location_id], updated_at: now)
      end
    end

    # ---- after commit -----------------------------------------------------------

    def notify(result)
      txn = result.stock_transaction
      payload = {
        organization_id: organization.id, stock_transaction_id: txn.id, kind:,
        item_ids: lines.map { |l| l.item.id }.uniq, location_ids: lines.map { |l| l.location.id }.uniq,
        reasons: lines.map { |l| l.reason.to_s }.uniq
      }
      ActiveRecord.after_all_transactions_commit do
        ActiveSupport::Notifications.instrument("stock_posted.inventory", payload)
      end
    end

    def decimal(value)
      case value
      when BigDecimal then value
      when Integer then BigDecimal(value)
      when Float then raise InvalidLine, "Quantities must not be floats"
      else BigDecimal(value.to_s.strip)
      end
    rescue ArgumentError
      raise InvalidLine, "#{value.inspect} isn't a valid quantity"
    end
  end
end
