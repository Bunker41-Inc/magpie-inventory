module Offline
  # What a phone or browser keeps to work with no connection (ADR-048): the items, places, categories, stock and places'
  # minimums a person works with, sent a page at a time, then only what changed since (lib/offline_store.js keeps it).
  #
  # Which items: all of them while the business has up to SMALL; past that, the ones stocked at the places the person
  # works (every place for someone not limited to some). Places are the ones they can see.
  #
  # The cursor is the device's position in each kind of record, (updated_at, id), so a page never skips rows that
  # share a timestamp. Once everything is caught up, positions step back to OVERLAP before the last page was read, so
  # rows committed a moment late still arrive next time (the device stores each by id, so a repeat is harmless). When what the person
  # keeps changes (the business passes SMALL, or their places change), the device starts again from nothing.
  class Catalog
    PAGE = 1_000
    SMALL = 5_000
    OVERLAP = 5.seconds
    KINDS = %i[items levels locations categories minimums].freeze
    EPOCH = [ "1970-01-01T00:00:00Z", 0 ].freeze

    def self.call(membership:, cursor: nil, page: PAGE, small: SMALL) = new(membership, cursor, page:, small:).call

    def initialize(membership, cursor, page: PAGE, small: SMALL)
      @membership = membership
      @organization = membership.organization
      @cursor = parse(cursor)
      @page = page
      @small = small
    end

    def call
      started = Inventory::Clock.now
      reset = @cursor["scope"] != scope
      cursor = reset ? {} : @cursor
      # Starting again: archived and deleted records aren't in what's sent, so earlier tombstones say nothing new.
      # Read before the records, so one written meanwhile still arrives.
      tombstones_after = reset ? last_tombstone_id : cursor.fetch("tombstones", 0).to_i
      next_cursor = { "scope" => scope }
      more = false
      data = {}

      positions = {}
      KINDS.each do |kind|
        after = cursor[kind.to_s] || EPOCH
        rows = keyset(relation(kind), after).limit(@page).to_a
        data[kind] = rows
        more ||= rows.size == @page
        positions[kind] = rows.any? ? [ rows.last.updated_at, rows.last.id ] : [ Time.zone.parse(after.first.to_s), after.last.to_i ]
      end
      KINDS.each do |kind|
        time, id = positions[kind]
        # Caught up: the next sync starts OVERLAP before this one, for rows committed a moment late. Not while pages
        # are still coming, or a page could come round again.
        time, id = [ started - OVERLAP, 0 ] if !more && time > started - OVERLAP
        next_cursor[kind.to_s] = [ time.iso8601(6), id ]
      end

      tombstones = reset ? [] : @organization.sync_tombstones.where("id > ?", tombstones_after).order(:id).limit(@page).to_a
      more ||= tombstones.size == @page
      next_cursor["tombstones"] = tombstones.last&.id || tombstones_after

      items = data[:items]
      # Stock newly at one of the person's places, for an item the device hasn't got (it has always had none here).
      if scope != "all"
        known = items.to_set(&:id)
        missing = data[:levels].map(&:item_id).uniq.reject { |id| known.include?(id) }
        items += item_scope.where(id: missing).to_a if missing.any?
      end

      {
        reset:, more:, cursor: next_cursor.to_json, scope:,
        items: preload(items).map { |item| item_json(item) },
        levels: data[:levels].map { |level| level_json(level) },
        locations: data[:locations].map { |location| location_json(location) },
        categories: data[:categories].map { |category| { id: category.id, name: category.name, parent_id: category.parent_id } },
        # A place's own minimum for an item (ADR-025), for restocking it offline.
        minimums: data[:minimums].map { |m| { id: m.id, item_id: m.item_id, location_id: m.location_id, min_quantity: Quantity.to_api(m.min_quantity), reorder_quantity: Quantity.to_api(m.reorder_quantity) } },
        tombstones: tombstones.filter_map { |t| { type: t.record_type, id: t.record_id } if %w[Item Location Category ReorderLevel].include?(t.record_type) },
        person: person_json
      }
    end

    # "all", or "stocked" with the places the person is limited to, if any: a change means starting again.
    def scope
      @scope ||= if @organization.items.active.count <= @small then "all"
      elsif @membership.restricted_to_locations? then "stocked:#{@membership.allowed_location_ids.sort.join(',')}"
      else "stocked"
      end
    end

    private

    def parse(cursor)
      JSON.parse(cursor.to_s).then { |h| h.is_a?(Hash) ? h : {} }
    rescue JSON::ParserError
      {}
    end

    def relation(kind)
      case kind
      when :items then item_scope
      when :levels then StockLevel.where(organization_id: @organization.id, location_id: visible_locations.select(:id)).includes(:lot)
      when :locations then visible_locations.active
      when :categories then @organization.categories.active
      when :minimums then ReorderLevel.where(organization_id: @organization.id, location_id: visible_locations.select(:id))
      end
    end

    def keyset(relation, (time, id))
      table = relation.klass.quoted_table_name
      relation.where("(#{table}.updated_at, #{table}.id) > (?, ?)", Time.zone.parse(time.to_s), id.to_i)
              .reorder(Arel.sql("#{table}.updated_at, #{table}.id"))
    end

    def item_scope
      items = @organization.items.active
      return items if scope == "all"
      items.where(id: StockLevel.where(organization_id: @organization.id, location_id: visible_locations.select(:id))
                                .where.not(quantity: 0).select(:item_id))
    end

    def visible_locations = @visible_locations ||= @membership.visible_locations

    def last_tombstone_id = @organization.sync_tombstones.maximum(:id).to_i

    def preload(items)
      ActiveRecord::Associations::Preloader.new(records: items, associations: [ :unit, :item_barcodes, :item_packs ]).call
      items
    end

    def item_json(item)
      # search_text: the name, SKU, other part numbers and custom field text, so search finds a part by any of them offline too.
      { id: item.id, number: item.number, code: item.code, name: item.name, sku: item.sku, search_text: item.search_text, description: item.description, item_type: item.item_type,
        unit: item.unit_label, decimal_places: item.decimal_places, serialized: item.serialized?, track_lots: item.track_lots?, track_expiry: item.track_expiry?,
        category_id: item.category_id, min_quantity: Quantity.to_api(item.min_quantity), reorder_quantity: Quantity.to_api(item.reorder_quantity),
        barcodes: item.item_barcodes.map(&:value),
        packs: item.item_packs.map { |p| { id: p.id, name: p.name, quantity: Quantity.to_api(p.quantity), barcodes: item.item_barcodes.select { |b| b.item_pack_id == p.id }.map(&:value) } },
        updated_at: item.updated_at.iso8601(6) }
    end

    def level_json(level)
      { id: level.id, item_id: level.item_id, location_id: level.location_id, lot_id: level.lot_id, lot_number: level.lot&.number,
        lot_expires_on: level.lot&.expires_on&.iso8601, quantity: Quantity.to_api(level.quantity) }
    end

    # position: places are listed as a tree offline too (Location.ordered).
    def location_json(location)
      { id: location.id, name: location.name, parent_id: location.parent_id, ancestor_ids: location.ancestor_ids, kind: location.kind,
        code: location.code, position: location.position }
    end

    # What the stock screens start on offline, as online (StockHabits, ADR-075): today's job reference (until the end of
    # the organization's day), this person's recent places and where they last moved something to, and their usual
    # amounts on Use and on writing off ({ item_id => amount }, ADR-080).
    def person_json
      habits = StockHabits.new(@membership)
      usual = ->(reasons) { habits.usual_quantities(reasons).transform_values { |amount| Quantity.to_api(amount) } }
      { job_reference: habits.job_reference_today, job_reference_until: habits.job_reference_until.iso8601,
        recent_place_ids: habits.recent_place_ids, last_destination_id: habits.last_destination_id,
        usual_use: usual.(%w[usage]), usual_waste: usual.(@organization.write_off_reasons) }
    end
  end
end
