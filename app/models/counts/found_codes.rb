module Counts
  # Codes scanned during a count that didn't match anything. Every scan keeps
  # its quantity, location and counter, so naming the code later -- as a new
  # item, or by linking it to an existing one -- counts what was scanned.
  # Nobody scans again. This is how a first stocktake builds the catalog.
  #
  # Works while counting and during review. The entries are attributed to the
  # person who scanned, recorded at the time they scanned. A new item's line
  # starts at zero and is marked "adjust", because a person just confirmed it
  # exists; completion then posts its stock through the ledger as usual.
  module FoundCodes
    Group = Data.define(:value, :scans) do
      def quantity = scans.sum(&:quantity)
      def locations = scans.filter_map(&:location).uniq
      def needs_location? = scans.any? { |scan| scan.location.nil? }
      def counters = scans.map(&:user).uniq
      def last_seen = scans.map(&:created_at).max
    end

    module_function

    def groups(count)
      count.unknown_scans.open.includes(:user, :location).order(:created_at).group_by(&:value)
           .map { |value, scans| Group.new(value:, scans:) }
    end

    # Creates an item for the code and counts its scans. Returns the item.
    def create_item!(count:, actor:, value:, name:, location: nil, unit: nil)
      scans = open_scans!(count, actor, value)
      item = nil
      StockCount.transaction do
        item = count.organization.items.create!(name: name.to_s.strip, unit:, created_by: actor.user)
        item.item_barcodes.create!(organization: count.organization, value:)
        record!(count, actor, scans, item, location, status: "created", new_item: true)
      end
      finish(count, actor, item, scans, "created")
      item
    end

    # Links the code to an existing item and counts its scans.
    def link!(count:, actor:, value:, item:, location: nil)
      scans = open_scans!(count, actor, value)
      raise Error, "Choose an item" unless item && item.organization_id == count.organization_id
      raise Error, "#{item.name} is archived" if item.archived?
      if item.serialized?
        raise Error, "#{item.name} is tracked by serial number. Add the serial numbers to it, then scan them."
      elsif item.track_lots?
        raise Error, "#{item.name} is tracked by lot. Link the code, then scan it again and choose the lot."
      end
      StockCount.transaction do
        item.item_barcodes.create!(organization: count.organization, value:) unless item.item_barcodes.exists?(value:)
        record!(count, actor, scans, item, location, status: "linked", new_item: false)
      end
      finish(count, actor, item, scans, "linked")
      item
    end

    def dismiss!(count:, actor:, value:)
      scans = open_scans!(count, actor, value)
      StockCountUnknownScan.where(id: scans.map(&:id)).update_all(status: "dismissed", resolved_by_id: actor.user_id, resolved_at: Time.current, updated_at: Time.current)
      Counts::Broadcaster.count_updated(count)
      scans.size
    end

    # ---- internals ------------------------------------------------------------

    def open_scans!(count, actor, value)
      raise Authorization::NotAuthorized, "You don't have permission to add items" unless actor.can?("items.manage")
      raise Conflict, "This count is #{count.status.humanize.downcase}" unless count.in_progress? || count.in_review?
      scans = count.unknown_scans.open.includes(:location, :user).where(value:).order(:created_at).to_a
      raise Conflict, "#{value} was already handled" if scans.empty?
      scans.filter_map(&:location).uniq.each do |location|
        unless actor.can?("counts.perform", location:) || actor.can?("counts.approve", location:)
          raise Authorization::NotAuthorized, "You can't count at #{location.name}"
        end
      end
      scans
    end

    def record!(count, actor, scans, item, fallback_location, status:, new_item:)
      if scans.any? { |scan| scan.location.nil? } && fallback_location.nil?
        raise Error, "Choose where #{scans.first.value} was found"
      end
      raise Error, "Choose a location in this count" if fallback_location && fallback_location.organization_id != count.organization_id

      lines = {}
      scans.each do |scan|
        location = scan.location || fallback_location
        line = lines[location.id] ||= line_for(count, actor, item, location, new_item:)
        StockCountEntry.create!(
          organization: count.organization, stock_count: count, line:, user: scan.user, mode: "add", quantity: scan.quantity,
          round: line.round, source: "scan", client_uuid: "found-code:#{scan.id}", scanned_value: scan.value,
          recorded_at: scan.created_at.clamp(count.started_at || scan.created_at, Time.current), created_at: Time.current
        )
        scan.update!(status:, resolved_item: item, resolved_by: actor.user, resolved_at: Time.current)
      end
      lines.each_value do |line|
        line.lock!
        line.recompute!
      end
      count.refresh_progress!
    end

    def line_for(count, actor, item, location, new_item:)
      existing = count.lines.find_by(item:, location:, lot_id: nil)
      return existing if existing
      attrs = { organization: count.organization, item:, location:, added_during_count: true,
                expected_quantity: new_item ? 0 : count.book_quantity_at_snapshot(item:, location:) }
      attrs.merge!(resolution: "adjust", resolved_by: actor.user, resolution_note: "New item found during the count") if new_item
      count.lines.create!(attrs)
    end

    def finish(count, actor, item, scans, action)
      count.lines.where(item:).find_each { |line| Counts::Broadcaster.line_updated(line) }
      Counts::Broadcaster.count_updated(count)
      AuditEvent.record("stock_count.code_#{action}", organization: count.organization, user: actor.user, auditable: count,
                        data: { value: scans.first.value, item_id: item.id, scans: scans.size, quantity: scans.sum(&:quantity).to_s("F") })
    end
  end
end
