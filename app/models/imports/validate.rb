module Imports
  # Preview step: parse every row, decide create / update / skip, find
  # duplicates, and add up what will actually happen (so people can verify the
  # numbers before and after importing): items added and updated, rows left
  # out, the stock each place gets, and the units and packs to be made.
  class Validate
    # A sales import (ADR-068) is checked by Sales::Parse: its rows are matched to items, not added as them.
    def self.call(import) = import.sales? ? Sales::Parse.call(import) : new(import).call

    # Numbers in a row that count the file's unit, and the ones that are money per unit.
    PER_UNIT_QUANTITIES = %w[quantity min_quantity max_quantity reorder_quantity location_min_quantity location_reorder_quantity].freeze
    PER_UNIT_MONEY = %w[cost price].freeze

    def initialize(import)
      @import = import
      @org = import.organization
      @parser = RowParser.new(import)
      @default_place = @org.locations.find_by(id: import.option(:default_location_id))
      @locations = LocationResolver.new(@org, site: LocationResolver.site_for(@org, @default_place&.id))
      @units = Units.new(@org, packs: import.option(:packs_from_units) != false)
      @variant_groups = {}
      @names = {}
    end

    def call
      raise ArgumentError, "Map a column to Name first" unless @import.mapping.value?("name")
      seen = {}
      @totals = { "file_quantity" => BigDecimal(0), "add_quantity" => BigDecimal(0), "add_value" => BigDecimal(0),
                  "set_change" => BigDecimal(0), "set_rows" => 0, "kept_rows" => 0, "skipped_rows" => 0, "place_rows" => 0,
                  "new_items" => Set.new, "updated_items" => Set.new, "set_lines" => Set.new,
                  "places" => Hash.new(0), "new_places" => Set.new, "new_units" => {}, "packs" => [], "pack_rows" => 0 }
      valid = invalid = 0

      @import.rows.find_each(batch_size: 1000) do |row|
        parsed, errors = @parser.parse(row.data)
        action = nil
        if @parser.place_row?(parsed)
          action = "place"
        elsif errors.empty? && (parsed["variant_group"] || parsed["variant_options"]) && (outcome = apply_variant(parsed, errors)) != true
          action = outcome == :leftover ? "skip" : nil
        elsif errors.empty?
          key = item_key(parsed)
          parsed["item_key"] = key
          # Later rows of the same item follow its first: added to, updated, or skipped with it.
          if (first = seen[key])
            existing = first[:existing]
            action = first[:action] == "create" ? "same_item" : first[:action]
            errors << first[:reason] if action == "skip"
          else
            existing = find_existing(parsed)
            if existing && !@import.option(:update_existing)
              action = "skip"
              errors << "Already exists (#{existing.name}) — tick “Update items that already exist” to change it"
            else
              action = existing ? "update" : "create"
            end
            seen[key] = { action:, existing:, reason: errors.last }
          end
          parsed["existing_item_id"] = existing&.id unless action == "skip"
          # Which place the row means, said in full: "Warehouse › Shelf A1", or "(new)" when it will be made.
          place = nil
          if parsed["location_path"].present?
            place = @locations.resolve(parsed["location_path"])
            parsed["location_label"] = place.label
            errors << place.error if place.error
          end
          check_unit(parsed, errors, existing) unless action == "skip"
          check_maximum(parsed, errors)
          quantity = parsed["quantity"]&.to_d
          if quantity&.positive?
            errors << "Choose a default location (or map a Location column) for rows with a quantity" unless parsed["location_path"].present? || @default_place
            @totals["file_quantity"] += quantity
          end
          tally_stock(parsed, place, existing, action) if errors.empty?
        end
        status = errors.empty? ? (action == "skip" ? "skipped" : "valid") : (action == "skip" ? "skipped" : "invalid")
        status == "valid" ? valid += 1 : (invalid += 1 if status == "invalid")
        tally_row(parsed, action, status)
        row.update_columns(parsed:, row_errors: errors, action:, status:, updated_at: Time.current)
      end

      # updated_at says when it was checked (ImportsController#checked_before_changes?), even when nothing else changed.
      @import.update!(status: "validated", valid_count: valid, error_count: invalid, updated_at: Time.current, totals: totals_for_storage)
      @import
    end

    private

    def totals_for_storage
      t = @totals
      { "file_quantity" => t["file_quantity"].to_s("F"), "add_quantity" => t["add_quantity"].to_s("F"), "add_value" => t["add_value"].to_s("F"),
        "set_change" => t["set_change"].to_s("F"), "expected_quantity" => (t["add_quantity"] + t["set_change"]).to_s("F"),
        "set_rows" => t["set_rows"], "kept_rows" => t["kept_rows"], "skipped_rows" => t["skipped_rows"], "place_rows" => t["place_rows"],
        "new_items" => t["new_items"].size, "updated_items" => t["updated_items"].size,
        # Rows of stock by place, names from the top, in the file's order: [[["Café", "Fridge"], 5, false], ...].
        "places" => t["places"].map { |names, count| [ names, count, t["new_places"].include?(names) ] },
        "new_units" => t["new_units"].values, "packs" => t["packs"].first(5), "pack_rows" => t["pack_rows"] }
    end

    def tally_row(parsed, action, status)
      @totals["skipped_rows"] += 1 if status == "skipped"
      return unless status == "valid"
      case action
      when "create", "same_item" then @totals["new_items"] << parsed["item_key"]
      when "update" then @totals["updated_items"] << parsed["item_key"]
      when "place" then @totals["place_rows"] += 1
      end
    end

    # The stock this row adds (to a new item) or sets (on one that exists, when that's ticked), and where.
    def tally_stock(parsed, place, existing, action)
      quantity = parsed["quantity"]&.to_d
      return if quantity.nil? || action == "skip" || (place.nil? && @default_place.nil?)
      if action.in?(%w[create same_item])
        return if quantity.zero?
        @totals["add_quantity"] += quantity
        @totals["add_value"] += quantity * (parsed["cost"]&.to_d || 0)
      elsif !@import.option(:update_quantities)
        parsed["stock_kept"] = true
        @totals["kept_rows"] += 1
        return
      else
        # Set to the file's count: the change is what's there now. Two rows for one place are added together (Run).
        location = place ? place.location : @default_place
        line = [ existing.id, location&.id || place&.label ]
        now = location && !@totals["set_lines"].include?(line) ? StockLevel.where(item: existing, location:).sum(:quantity).to_d : 0
        @totals["set_lines"] << line
        parsed["quantity_now"] = now.to_s("F")
        @totals["set_change"] += quantity - now
        @totals["set_rows"] += 1
      end
      names = place ? (@names[place.label] ||= place.names) : (@names[@default_place.id] ||= @default_place.path.map(&:name))
      @totals["places"][names] += 1
      @totals["new_places"] << names if place&.new?
    end

    # The unit the file names, matched to the organization's (Units): the one it has, a common one to add, a
    # container with a count (counted one by one, with the container as a pack), or a new unit, listed in the
    # preview. A quantity with more decimal places than its unit allows is a problem, not rounded.
    def check_unit(parsed, errors, existing)
      word = parsed["unit"]
      match = word.present? ? @units.match(word, name: parsed["group_name"] || parsed["name"], pack_name: parsed["pack_name"], pack_quantity: parsed["pack_quantity"]) : nil
      # An item's unit doesn't change once it has stock history (Item#locked attributes).
      applies = match && !(existing && existing.has_movements?)
      if match&.pack?
        factor = match.pack_quantity.to_d
        parsed["file_quantity"] = parsed["quantity"]
        parsed["file_unit"] = word
        PER_UNIT_QUANTITIES.each { |k| parsed[k] = (parsed[k].to_d * factor).to_s("F") if parsed[k] }
        PER_UNIT_MONEY.each { |k| parsed[k] = (parsed[k].to_d / factor).round(4).to_s("F") if parsed[k] }
        parsed["pack_name"], parsed["pack_quantity"] = match.pack_name, factor.to_s("F") if parsed["pack_name"].blank?
        @totals["pack_rows"] += 1
        @totals["packs"] << [ parsed["name"], match.pack_name, factor.to_s("F") ]
      end
      decimal_places, unit = if applies then [ match.decimal_places, match.name ]
      elsif existing then [ existing.decimal_places, existing.unit&.name || "Each" ]
      else [ 0, "Each" ]
      end
      if applies
        parsed["unit_name"] = match.name
        if match.new?
          parsed["unit_new"] = true
          spec = (@totals["new_units"][match.key] ||= { "name" => match.name, "abbreviation" => match.abbreviation, "decimal_places" => match.decimal_places, "rows" => 0 })
          spec["rows"] += 1
          # A new unit allows the fractions the file has, so nothing is rounded.
          spec["decimal_places"] = [ spec["decimal_places"], decimals(parsed["quantity"]) ].max.clamp(0, 4)
          return
        end
      end
      quantity = parsed["quantity"]&.to_d
      return unless quantity && quantity.round(decimal_places) != quantity
      errors << if decimal_places.zero?
        "Quantity #{Quantity.format(quantity)} isn't a whole number, and #{unit} counts whole ones. Add a Unit column (kg, L) for amounts with decimals"
      else
        "Quantity #{Quantity.format(quantity)} has more than #{decimal_places} decimal places for #{unit}"
      end
    end

    def decimals(text) = text.to_s.include?(".") ? text.to_s.split(".").last.sub(/0+\z/, "").length : 0

    # A min/max list: Usually reorder is what fills it back up, Max − Min, unless the file has its own.
    def check_maximum(parsed, errors)
      max = parsed["max_quantity"]&.to_d or return
      min = parsed["min_quantity"]&.to_d || 0
      if max < min then errors << "Maximum #{Quantity.format(max)} is less than the minimum #{Quantity.format(min)}"
      elsif parsed["reorder_quantity"].nil? && max > min then parsed["reorder_quantity"] = (max - min).to_s("F")
      end
    end

    # Sizes and colours (ADR-034). Rows of one product share a Handle (or a
    # name); later rows may leave the name and option names out, as Shopify's
    # export does, so they come from the product's first row. Each variant is
    # named "Tee – Black / M". False when the row can't be named; :leftover
    # for a product's extra rows with no variant in them (Shopify's image rows).
    def apply_variant(parsed, errors)
      key = (parsed["variant_group"].presence || parsed["name"]).to_s.downcase
      group = (@variant_groups[key] ||= { "name" => nil, "options" => nil })
      group["name"] ||= parsed["name"].presence
      return (errors << "Name is missing") && false if group["name"].nil?
      options = parsed["variant_options"]
      if options.present?
        group["options"] ||= options.keys
        names = options.keys.each_with_index.map { |n, i| n.match?(/\AOption \d\z/) && group["options"][i] ? group["options"][i] : n }
        parsed["variant_options"] = names.zip(options.values).to_h
        parsed["group_name"] = group["name"]
        parsed["name"] = "#{group['name']}#{Items::Variants::SEPARATOR}#{options.values.join(' / ')}".first(190)
      elsif group["options"] && parsed.values_at("sku", "quantity", "barcode", "price", "cost").all?(&:blank?)
        return :leftover
      elsif parsed["name"].blank?
        parsed["name"] = group["name"]
      end
      true
    end

    def item_key(parsed)
      sku = parsed["sku"].to_s.strip.downcase
      sku.present? ? "sku:#{sku}" : "name:#{parsed['name'].to_s.downcase}"
    end

    def find_existing(parsed)
      case @import.option(:match_by)
      when "barcode"
        value = parsed["barcode"] or return nil
        @org.item_barcodes.find_by(lookup_value: Barcodes::Normalizer.lookup_value(value))&.item
      when "name" then @org.items.find_by("lower(name) = ?", parsed["name"].to_s.downcase)
      else
        sku = parsed["sku"].presence
        sku ? @org.items.find_by("lower(sku) = ?", sku.downcase) : @org.items.find_by("lower(name) = ?", parsed["name"].to_s.downcase)
      end
    end
  end
end
