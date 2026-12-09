module Items
  # Set suggested minimums (ADR-078): every minimum how fast things are used suggests (Inventory::Forecast), for items
  # with no minimum at all and for minimums far from what usage says, narrowed by category, vendor or place. Nothing
  # changes until the chosen ones are set (apply!): each is recorded in the audit log with what it was, under one batch,
  # and the batch can be put back (put_back!) as long as nobody has changed those minimums since.
  class SuggestedMinimums
    LIMIT = 500
    KINDS = { "new" => "No minimum yet", "low" => "Minimum too low", "high" => "Minimum higher than needed" }.freeze
    # How long after setting them the minimums can be put back from the page that set them.
    PUT_BACK_WITHIN = 1.day
    SOURCE = "suggested_minimums".freeze

    Result = Data.define(:count, :batch, :errors) do
      def ok? = errors.empty?
    end

    attr_reader :filters

    def initialize(organization, membership:, filters: {}, forecast: Inventory::Forecast.new(organization))
      @org, @membership, @filters, @forecast = organization, membership, filters, forecast
    end

    def category = (id = filters[:category].presence) && @org.categories.find_by(id:)
    def vendor = (id = filters[:vendor].presence) && @org.vendors.find_by(id:)
    def location = (id = filters[:location].presence) && @membership.visible_locations.find_by(id:)
    def kind = KINDS.key?(filters[:kind].to_s) ? filters[:kind].to_s : nil

    # Every suggestion that passes the filters, by item name, the item's own before its places'.
    def all
      @all ||= begin
        rates = candidates.to_a
        with_places = @org.reorder_levels.where(item_id: rates.map(&:item_id).uniq).distinct.pluck(:item_id).to_set
        levels = place_levels(rates)
        found = rates.filter_map do |rate|
          if rate.location_id.nil?
            next unless @membership.can?("items.manage")
            @forecast.suggestion(rate.item, rate:, place_minimums: with_places.include?(rate.item_id))
          elsif (level = levels[[ rate.item_id, rate.location_id ]])
            @forecast.place_suggestion(level, rate)
          end
        end
        found = found.select { |s| s.kind == kind } if kind
        found.sort_by { |s| [ s.item.name.downcase, s.item.id, s.location ? 1 : 0, s.location&.path_name.to_s ] }
      end
    end

    def suggestions = all.first(LIMIT)
    def total = all.size
    def truncated? = total > LIMIT

    # Sets the minimums ticked in `rows` ({ "item_id-location_id" => { apply:, min_quantity:, reorder_quantity: } }), all
    # or none: a row that doesn't save leaves everything as it was and says why.
    def self.apply!(organization, membership:, rows:)
      batch = SecureRandom.uuid
      errors = []
      count = 0
      ActiveRecord::Base.transaction do
        rows.each do |key, row|
          next unless row["apply"] == "1"
          record, item = target(organization, membership, key)
          next unless record
          minimum = Quantity.parse(row["min_quantity"])
          reorder = row["reorder_quantity"].to_s.strip.present? ? Quantity.parse(row["reorder_quantity"]) : nil
          if minimum.nil? || (row["reorder_quantity"].to_s.strip.present? && reorder.nil?)
            errors << "#{item.name}: type a number"
            next
          end
          record.assign_attributes(min_quantity: minimum, reorder_quantity: reorder)
          next unless record.changed?
          if record.save
            count += 1
            audit(record, item, batch:, from: SOURCE)
          else
            errors << "#{item.name}#{" at #{record.location.name}" if record.is_a?(ReorderLevel)}: #{record.errors.full_messages.to_sentence}"
          end
        end
        raise ActiveRecord::Rollback if errors.any?
      end
      Result.new(count: errors.any? ? 0 : count, batch:, errors:)
    end

    # Puts back what a batch set, minimum by minimum, where nobody has changed it since. Returns [put back, left].
    def self.put_back!(organization, membership:, batch:)
      events = organization.audit_events.where(user_id: membership.user_id, action: %w[item.updated item.minimum_set], created_at: PUT_BACK_WITHIN.ago..)
                           .where("audit_events.data->>'batch' = ? AND audit_events.data->>'from' = ?", batch.to_s, SOURCE)
      put_back = left = 0
      ActiveRecord::Base.transaction do
        events.each do |event|
          item = organization.items.find_by(id: event.auditable_id) if event.auditable_type == "Item"
          location_id = event.data["location_id"]
          record = location_id ? item&.reorder_levels&.find_by(location_id:) : item
          changes = event.data["changes"].to_h.slice("min_quantity", "reorder_quantity")
          next if record.nil? || changes.empty?
          allowed = location_id ? membership.can?("items.manage", location: record.location) : membership.can?("items.manage")
          if allowed && changes.all? { |attribute, (_, to)| same?(record[attribute], to) }
            record.update!(changes.transform_values(&:first))
            audit(record, item, batch:, from: "put_back")
            put_back += 1
          else
            left += 1
          end
        end
      end
      [ put_back, left ]
    end

    def self.same?(value, recorded) = recorded.nil? ? value.nil? : value.present? && value.to_d == BigDecimal(recorded.to_s)

    # The item, or its minimum at a place, a row's key names; nil for one this person can't change or that's gone.
    def self.target(organization, membership, key)
      item_id, location_id = key.to_s.split("-", 2)
      item = organization.items.active.find_by(id: item_id) or return
      if location_id.present?
        level = item.reorder_levels.includes(:location).find_by(location_id:)
        level && membership.can?("items.manage", location: level.location) ? [ level, item ] : nil
      elsif membership.can?("items.manage")
        [ item, item ]
      end
    end

    def self.audit(record, item, batch:, from:)
      changes = record.saved_changes.slice("min_quantity", "reorder_quantity")
      if record.is_a?(ReorderLevel)
        AuditEvent.record("item.minimum_set", auditable: item, data: { location_id: record.location_id, location: record.location.path_name, changes:, from:, batch: })
      else
        AuditEvent.record("item.updated", auditable: item, data: { changes:, from:, batch: })
      end
    end
    private_class_method :target, :audit, :same?

    private

    # Rates worked out (enough history), for active items, narrowed by the filters.
    def candidates
      rates = UsageRate.where(organization_id: @org.id).known.joins(:item).where(items: { archived_at: nil })
                       .includes(:location, item: %i[vendor unit item_packs category])
      rates = rates.where(items: { category_id: Category.subtree_of(category).select(:id) }) if category
      rates = rates.where(items: { vendor_id: vendor.id }) if vendor
      if location
        places = Location.subtree_of(location).select(:id)
        stocked = StockLevel.where(organization_id: @org.id, location_id: places).where.not(quantity: 0).select(:item_id)
        rates = rates.where(location_id: nil, item_id: stocked).or(rates.where(location_id: places))
      end
      rates
    end

    # The place minimums these rates are for, that this person can see: { [item_id, location_id] => ReorderLevel }.
    def place_levels(rates)
      pairs = rates.select(&:location_id)
      return {} if pairs.empty?
      @org.reorder_levels.current.visible_to(@membership).where(item_id: pairs.map(&:item_id).uniq, location_id: pairs.map(&:location_id).uniq)
          .includes(:location, item: %i[vendor unit item_packs]).index_by { |level| [ level.item_id, level.location_id ] }
    end
  end
end
