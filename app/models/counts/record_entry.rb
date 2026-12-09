module Counts
  # Records one counting action (a scan, a typed quantity, a +/- tap) from the
  # web UI, the API, the native apps or an offline replay.
  #
  # * Idempotent by client_uuid: retries and offline replays never double count.
  # * Never changes stock — only the count line's counted quantity.
  # * Unknown codes are saved with their quantity, not guessed. Naming the code
  #   later counts them (Counts::FoundCodes), so a first stocktake can start
  #   with an empty catalog.
  # * Packs (ADR-026): a scanned pack barcode counts the whole pack, and
  #   `packs` ({ "<pack id>" => 40, "each" => 7 }) counts in packs. The server
  #   works out the total; the breakdown is kept on the entry.
  # * Items found where they weren't expected get a new line (expected = the
  #   book quantity at the snapshot) if they're inside the count's scope.
  # * Lots: a lot-tracked item without one line to count on raises LotNeeded.
  #   `lot_number` names the lot: an existing one, or a new lot (with
  #   `lot_expires_on`) created with the entry. Stock still only changes when
  #   the count is completed.
  class RecordEntry
    Result = Data.define(:status, :line, :entry, :unknown_scan, :location, :message, :replayed) do
      def ok? = status == :ok
    end

    MAX_QUANTITY = BigDecimal("1000000")

    def self.call(**) = new(**).call

    def initialize(count:, actor:, client_uuid:, quantity: 1, mode: "add", line: nil, item: nil, location: nil, lot: nil,
                   item_unit: nil, code: nil, symbology: nil, source: "manual", recorded_at: nil, sent_at: nil, device_id: nil, packs: nil,
                   lot_number: nil, lot_expires_on: nil)
      @count, @actor = count, actor
      @packs = packs.presence
      @client_uuid = client_uuid.to_s
      @quantity_input, @mode = quantity, mode.to_s
      @line, @item, @location, @lot, @item_unit = line, item, location, lot, item_unit
      @lot_number, @lot_expires_on = lot_number.to_s.strip.presence, lot_expires_on
      @code, @symbology = code, symbology
      @source = %w[scan manual offline import].include?(source.to_s) ? source.to_s : "manual"
      @client_recorded_at, @client_sent_at, @device_id = recorded_at, sent_at, device_id
    end

    def call
      validate_request!
      if (existing = replay)
        return existing
      end
      # After the replay: an entry already saved is answered as saved even once counting has closed, as when the
      # native app's queue sent it and then finished the count before the web app's outbox sent the same entry.
      raise Conflict, conflict_message unless @count.in_progress?

      resolve_code! if @code.present? && @line.nil? && @item.nil?
      return @unknown_result if @unknown_result
      return location_result if @location_only

      line = find_or_build_line!
      authorize_location!(line.location)
      @pack ||= pack_from_code(line.item) if @code.present? && @item_unit.nil? && @packs.nil?
      quantity = parse_quantity!(line.item)

      entry = nil
      StockCount.transaction do
        line.lot.save! if line.lot&.new_record?
        line.save! if line.new_record?
        entry = StockCountEntry.create!(
          organization: @count.organization, stock_count: @count, line:, user: @actor.user, mode: @mode, quantity:,
          round: line.round, source: @source, client_uuid: @client_uuid, scanned_value: @code&.first(512),
          item_unit: @item_unit, device_id: @device_id&.first(100), recorded_at: recorded_at, created_at: Time.current,
          packs: @entry_packs || {}
        )
        line.lock!
        line.recompute!
        @count.refresh_progress!
      end
      broadcast(line)
      Result.new(status: :ok, line:, entry:, unknown_scan: nil, location: line.location, message: line.item.name, replayed: false)
    rescue ActiveRecord::RecordNotUnique => e
      raise unless e.message.include?("idempotency")
      replay || raise
    end

    private

    def validate_request!
      raise ArgumentError, "client_uuid required" if @client_uuid.blank? || @client_uuid.length > 100
      raise Authorization::NotAuthorized, "You're not assigned to this count" unless @count.counter?(@actor)
      raise ArgumentError, "Unknown mode" unless %w[add set].include?(@mode)
    end

    def conflict_message
      case @count.status
      when "in_review" then "Counting has finished on this count. Ask someone who approves counts to send it back for a recount."
      when "completed" then "This count is already completed."
      when "voided" then "This count was cancelled."
      else "This count hasn't started yet."
      end
    end

    def replay
      if (entry = StockCountEntry.find_by(organization_id: @count.organization_id, client_uuid: @client_uuid))
        raise Conflict, "That entry belongs to a different count" unless entry.stock_count_id == @count.id
        return Result.new(status: :ok, line: entry.line, entry:, unknown_scan: nil, location: entry.line.location, message: entry.line.item.name, replayed: true)
      end
      if (scan = StockCountUnknownScan.find_by(organization_id: @count.organization_id, client_uuid: @client_uuid))
        return Result.new(status: :unknown, line: nil, entry: nil, unknown_scan: scan, location: scan.location, message: unknown_message(scan.value, scan.location), replayed: true)
      end
      nil
    end

    def resolve_code!
      resolution = Barcodes::Resolver.call(organization: @count.organization, membership: @actor, value: @code, symbology: @symbology)
      case resolution.kind
      when :item
        @item = resolution.item
        @pack = resolution.pack
      when :unit
        @item = resolution.item
        @item_unit = resolution.record
      when :location
        @location = resolution.record
        @location_only = true
      else
        record_unknown!
      end
    end

    def record_unknown!
      authorize_location!(@location) if @location
      scan = StockCountUnknownScan.create!(
        organization: @count.organization, stock_count: @count, location: @location, user: @actor.user,
        value: Barcodes::Normalizer.clean(@code), quantity: (Quantity.parse(@quantity_input.to_s) || 1).abs, client_uuid: @client_uuid
      )
      @unknown_result = Result.new(status: :unknown, line: nil, entry: nil, unknown_scan: scan, location: @location, message: unknown_message(scan.value, @location), replayed: false)
    rescue ActiveRecord::RecordNotUnique
      @unknown_result = replay
    end

    def unknown_message(value, location)
      return "New code #{value}: saved with its quantity. It's counted once it's named." if location
      "New code #{value}: saved with its quantity. Say where it was when it's named." # All locations: no place yet
    end

    def location_result
      authorize_location!(@location)
      Result.new(status: :location, line: nil, entry: nil, unknown_scan: nil, location: @location, message: "Now counting in #{@location.name}", replayed: false)
    end

    def find_or_build_line!
      if @line
        raise Conflict, "That line belongs to another count" unless @line.stock_count_id == @count.id
        return @line
      end
      raise ArgumentError, "Choose an item" unless @item
      raise ArgumentError, "Choose where you're counting (Counting at…), then scan #{@item.name} again" unless @location
      raise Conflict, "Item not found" unless @item.organization_id == @count.organization_id && @location.organization_id == @count.organization_id

      @lot ||= named_lot if @lot_number && @item.track_lots?
      candidates = @count.lines.where(item: @item, location: @location)
      candidates = @lot.new_record? ? candidates.none : candidates.where(lot: @lot) if @lot
      found = candidates.to_a
      return found.first if found.size == 1
      raise LotNeeded.new("#{@item.name} has several lots at #{@location.name}. Which lot is this?", item: @item, location: @location) if found.size > 1
      raise OutOfScope, "#{@item.name} at #{@location.name} isn't part of this count" unless Scope.new(@count).includes?(@item, @location)
      if @item.track_lots? && @lot.nil?
        authorize_location!(@location) # asked only of someone who can count here
        raise LotNeeded.new("Which lot of #{@item.name} is this?", item: @item, location: @location)
      end

      # A lot that's new to Magpie had nothing here when counting began.
      expected = @lot&.new_record? ? 0 : @count.book_quantity_at_snapshot(item: @item, location: @location, lot: @lot)
      @count.lines.build(organization: @count.organization, item: @item, location: @location, lot: @lot,
                         expected_quantity: expected, added_during_count: true)
    end

    # The lot with that number (any case), or a new one, saved with the entry.
    def named_lot
      raise ArgumentError, "Lot numbers are at most 60 characters" if @lot_number.length > 60
      @item.lots.find_by("lower(number) = ?", @lot_number.downcase) ||
        @item.lots.build(organization: @count.organization, number: @lot_number, expires_on: parse_expiry)
    end

    def parse_expiry
      return nil if @lot_expires_on.blank?
      Date.iso8601(@lot_expires_on.to_s)
    rescue Date::Error
      raise ArgumentError, "Enter the expiry date as a date"
    end

    def authorize_location!(location)
      raise Authorization::NotAuthorized, "You can't count at #{location.name}" unless @actor.can?("counts.perform", location:)
    end

    def parse_quantity!(item)
      quantity = @packs ? quantity_from_packs!(item) : parse_number(@quantity_input)
      raise ArgumentError, "Enter a number" if quantity.nil?
      if @pack && !@item_unit && !@packs
        @entry_packs = { @pack.id.to_s => Quantity.to_api(quantity) }
        quantity *= @pack.quantity
      end
      raise ArgumentError, "Quantity is too large" if quantity.abs > MAX_QUANTITY
      raise ArgumentError, "Quantity can't be negative" if @mode == "set" && quantity.negative?
      raise ArgumentError, "Quantity must not be zero" if @mode == "add" && quantity.zero?
      unless quantity.round(item.decimal_places) == quantity
        raise ArgumentError, item.decimal_places.zero? ? "#{item.name} is counted in whole numbers" : "#{item.name} allows #{item.decimal_places} decimal places"
      end
      quantity = BigDecimal(1) if @item_unit && @mode == "add"
      quantity
    end

    def parse_number(value) = value.is_a?(Numeric) && !value.is_a?(Float) ? BigDecimal(value) : Quantity.parse(value.to_s)

    # The pack a scanned barcode is printed on, when the device already matched the code to a line.
    def pack_from_code(item)
      candidates = Barcodes::Normalizer.lookup_candidates(Barcodes::Normalizer.clean(@code), symbology: @symbology)
      item.item_barcodes.where.not(item_pack_id: nil).includes(:item_pack).find_by(lookup_value: candidates)&.item_pack
    end

    def quantity_from_packs!(item)
      raise ArgumentError, "Serial numbers are counted by scanning each one" if @item_unit || item.serialized?
      packs = item.item_packs.index_by { |pack| pack.id.to_s }
      breakdown = {}
      total = @packs.to_h.sum(BigDecimal(0)) do |key, raw|
        next 0 if raw.to_s.strip.empty?
        n = parse_number(raw)
        raise ArgumentError, "Enter a number" if n.nil?
        raise ArgumentError, "Quantity can't be negative" if n.negative?
        multiplier = key.to_s == "each" ? 1 : packs[key.to_s]&.quantity
        raise ArgumentError, "That pack isn't one of #{item.name}'s" unless multiplier
        breakdown[key.to_s] = Quantity.to_api(n)
        n * multiplier
      end
      raise ArgumentError, "Enter how many you counted" if breakdown.empty?
      @entry_packs = breakdown
      total
    end

    # Server receipt time, or — for offline entries — the device's recorded
    # time corrected for clock skew using the device's send time, clamped to
    # [count start, now].
    def recorded_at
      now = Inventory::Clock.now
      return now unless @source == "offline" && @client_recorded_at.present?
      device_recorded = Time.zone.parse(@client_recorded_at.to_s)
      device_sent = @client_sent_at.present? ? Time.zone.parse(@client_sent_at.to_s) : nil
      corrected = device_sent ? device_recorded + (now - device_sent) : device_recorded
      corrected.clamp(@count.started_at, now)
    rescue ArgumentError, TypeError
      now
    end

    def broadcast(line)
      Counts::Broadcaster.line_updated(line)
    end
  end
end
