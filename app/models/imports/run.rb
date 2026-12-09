module Imports
  # Applies a validated import. Rows for the same item (same SKU or name) are
  # grouped: one item, stock at each location. Each group commits on its own
  # with a ledger idempotency key, so a crashed or retried import never creates
  # duplicates or adds stock twice; already-imported rows are skipped.
  class Run
    def self.call(import) = new(import).call

    def initialize(import)
      @import = import
      @org = import.organization
      @membership = import.user.membership_for(@org)
      @cache = Hash.new { |h, k| h[k] = {} }
      @locations = LocationResolver.new(@org, site: LocationResolver.site_for(@org, import.option(:default_location_id)))
    end

    def call
      raise Authorization::NotAuthorized, "You no longer have permission to import" unless @membership&.can?("data.import") && @membership.can?("items.manage")
      @import.update!(status: "importing", started_at: @import.started_at || Time.current)

      create_place_rows
      groups = @import.rows.where(status: "valid").where.not(action: "place").order(:row_number).group_by { |r| r.parsed["item_key"] }
      groups.each_value { |rows| import_group(rows) }

      imported = StockMovement.joins(:stock_transaction).where(organization: @org, stock_transactions: { source_type: "Import", source_id: @import.id })
      @import.update!(status: "completed", completed_at: Time.current,
                      totals: @import.totals.merge("imported_quantity" => imported.sum(:quantity_delta).to_d.to_s("F"),
                                                   "imported_value" => imported.sum("quantity_delta * COALESCE(unit_cost, 0)").to_d.to_s("F")))
      Alerts::Notifier.deliver(organization: @org, users: [ @import.user ], kind: "import_export",
                               title: "Import finished: #{@import.created_count} added, #{@import.updated_count} updated",
                               url_path: "/imports/#{@import.id}")
      @import
    rescue StandardError => e
      @import.update!(status: "failed", failure: e.message.first(500))
      raise
    end

    private

    def create_place_rows
      @import.rows.where(status: "valid", action: "place").find_each do |row|
        path = Array(row.parsed["location_path"]) + [ row.parsed["name"] ].compact_blank
        begin
          location_for(path) if path.any?
          row.update_columns(status: "imported", updated_at: Time.current)
        rescue Inventory::Ledger::InvalidLine, ActiveRecord::RecordInvalid => e
          row.update_columns(status: "failed", row_errors: row.row_errors + [ e.message ], updated_at: Time.current)
          @import.increment!(:error_count)
        end
      end
    end

    def import_group(rows)
      first = rows.first.parsed
      item = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        item = first["existing_item_id"] ? @org.items.find(first["existing_item_id"]) : @org.items.build(created_by: @import.user)
        created = item.new_record?
        item.assign_attributes(item_attributes(first, item))
        item.save!
        assign_variant(item, first)
        rows.flat_map { |r| [ r.parsed["barcode"], r.parsed["barcode_2"], *r.parsed["barcodes"] ] }.compact_blank.uniq.each { |value| add_barcode(item, value) }
        set_pack(item, first)
        # The place structure comes across even without quantities (a Trakr export has none).
        rows.each { |r| location_for(r.parsed["location_path"]) if r.parsed["location_path"].present? }
        post_stock(item, rows, created)
        set_minimums(item, rows)
        ImportRow.where(id: rows.map(&:id)).update_all(status: "imported", item_id: item.id, updated_at: Time.current)
        @import.increment!(created ? :created_count : :updated_count)
      end
    rescue ActiveRecord::RecordInvalid, Inventory::Ledger::Error, Authorization::NotAuthorized => e
      message = e.respond_to?(:record) ? e.record.errors.full_messages.to_sentence : e.message
      ImportRow.where(id: rows.map(&:id)).update_all([ "status = 'failed', row_errors = row_errors || ?::jsonb, updated_at = now()", [ message ].to_json ])
      @import.increment!(:error_count, rows.size)
    ensure
      @import.increment!(:processed_count, rows.size)
    end

    def item_attributes(p, item)
      attrs = { name: p["name"] }
      attrs[:sku] = p["sku"] if p["sku"]
      attrs[:description] = p["description"] if p["description"]
      attrs[:notes] = p["notes"] if p["notes"]
      %w[min_quantity reorder_quantity cost price].each { |k| attrs[k.to_sym] = p[k] if p[k] }
      attrs[:vendor_sku] = p["vendor_sku"] if p["vendor_sku"]
      attrs[:part_numbers] = (item.part_numbers + p["part_numbers"]).uniq(&:downcase).first(20) if p["part_numbers"]
      attrs[:item_type] = p["item_type"] if p["item_type"]
      attrs[:vendor] = vendor_for(p["vendor"]) if p["vendor"]
      attrs[:category] = category_for(p["category_path"]) if p["category_path"].present?
      attrs[:unit] = unit_for(p) if p["unit"] && !item.has_movements?
      attrs[:tag_names] = (item.persisted? ? item.tag_names : []) + p["tags"] if p["tags"]
      attrs[:custom_fields] = item.custom_fields.merge(p["custom_fields"]) if p["custom_fields"]
      attrs
    end

    # Sizes and colours (ADR-034): the product the row's variant belongs to,
    # found by name or made, gaining any new option name (up to three).
    def assign_variant(item, parsed)
      options = parsed["variant_options"].presence or return
      name = parsed["group_name"].presence or return
      group = @cache[:groups][name.downcase] ||= @org.item_groups.where("lower(name) = ?", name.downcase).first ||
                                                 @org.item_groups.create!(name: name.first(150), option_names: options.keys.first(ItemGroup::MAX_OPTIONS))
      missing = options.keys - group.option_names
      group.update!(option_names: group.option_names + missing) if missing.any? && group.option_names.size + missing.size <= ItemGroup::MAX_OPTIONS
      item.update!(item_group: group, variant_options: options) unless item.item_group_id == group.id && item.variant_options == options
    end

    def add_barcode(item, value)
      lookup = Barcodes::Normalizer.lookup_value(value)
      existing = @org.item_barcodes.find_by(lookup_value: lookup)
      return if existing&.item_id == item.id
      raise Inventory::Ledger::InvalidLine, "Barcode #{value} already belongs to #{existing.item.name}" if existing
      item.item_barcodes.create!(organization: @org, value:)
    end

    def post_stock(item, rows, created)
      lines = rows.filter_map do |row|
        qty = row.parsed["quantity"]&.to_d
        next if qty.nil? || (created && qty.zero?)
        next unless created || @import.option(:update_quantities)
        location = row.parsed["location_path"].present? ? location_for(row.parsed["location_path"]) : default_location
        raise Inventory::Ledger::InvalidLine, "No location for row #{row.row_number}" unless location
        qty = qty.round(item.decimal_places)
        lot = item.track_lots? ? item.lots.find_or_create_by!(organization: @org, number: "Imported") : nil
        Inventory::Ledger::Line.new(item:, location:, quantity: qty, reason: "import", lot:, mode: created ? :delta : :set)
      end
      return if lines.empty?
      merged = lines.group_by(&:key).map do |_, same|
        same.size == 1 ? same.first : same.first.tap { |l| l.quantity = same.sum(&:quantity) }
      end
      Inventory::Ledger.post!(organization: @org, actor: @membership, kind: "import", lines: merged, source: @import,
                              idempotency_key: "import:#{@import.id}:#{Digest::SHA256.hexdigest(rows.first.parsed['item_key'])}",
                              note: "Imported from #{@import.filename}")
    end

    # "Case" with 12 becomes an item pack (ADR-026); "Each" / 1 is the item itself.
    def set_pack(item, parsed)
      name, quantity = parsed["pack_name"].presence, parsed["pack_quantity"]&.to_d
      return if name.nil? || quantity.nil? || quantity == 1 || name.casecmp?("each")
      pack = item.item_packs.find_by("lower(name) = ?", name.downcase) || item.item_packs.build(organization: @org, name:)
      pack.update!(quantity:)
    end

    # "Minimum at this location" applies to the row's location (or the default).
    def set_minimums(item, rows)
      rows.each do |row|
        min = row.parsed["location_min_quantity"] or next
        location = row.parsed["location_path"].present? ? location_for(row.parsed["location_path"]) : default_location
        raise Inventory::Ledger::InvalidLine, "No location for the minimum in row #{row.row_number}" unless location
        raise Authorization::NotAuthorized, "You can't set minimums at #{location.name}" unless @membership.can?("items.manage", location:)
        level = item.reorder_levels.find_or_initialize_by(organization: @org, location:)
        level.update!(min_quantity: min, reorder_quantity: row.parsed["location_reorder_quantity"] || level.reorder_quantity)
      end
    end

    def default_location
      @default_location ||= @org.locations.find_by(id: @import.option(:default_location_id))
    end

    # Existing places are found the way the preview found them (LocationResolver), so a file
    # that says "Shelf A1" uses Warehouse › Shelf A1 instead of making a second Shelf A1.
    def location_for(path) = @locations.find_or_create(path)

    def category_for(path)
      @cache[:categories][path] ||= path.inject(nil) do |parent, name|
        @org.categories.where(parent:).find_by("lower(name) = ?", name.downcase) || @org.categories.create!(name: name.first(100), parent:)
      end
    end

    def vendor_for(name)
      @cache[:vendors][name.downcase] ||= @org.vendors.find_by("lower(name) = ?", name.downcase) || @org.vendors.create!(name: name.first(120))
    end

    # The unit the preview matched (Validate#check_unit): the organization's, or one it listed under New units.
    def unit_for(parsed)
      name = parsed["unit_name"] || Units.new(@org).match(parsed["unit"])&.name or return nil
      @cache[:units][name.downcase] ||= @org.units.find_by("lower(name) = ?", name.downcase) || begin
        spec = Array(@import.totals["new_units"]).find { |u| u["name"].casecmp?(name) } ||
               Units.new(@org).match(parsed["unit"]).then { |m| { "abbreviation" => m.abbreviation, "decimal_places" => m.decimal_places } }
        @org.units.create!(name:, abbreviation: spec["abbreviation"], decimal_places: spec["decimal_places"])
      end
    end
  end
end
