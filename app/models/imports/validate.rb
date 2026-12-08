module Imports
  # Preview step: parse every row, decide create / update / skip, find
  # duplicates, and total up what the file says (so people can verify the
  # numbers before and after importing).
  class Validate
    # A sales import (ADR-068) is checked by Sales::Parse: its rows are matched to items, not added as them.
    def self.call(import) = import.sales? ? Sales::Parse.call(import) : new(import).call

    def initialize(import)
      @import = import
      @org = import.organization
      @parser = RowParser.new(import)
      @locations = LocationResolver.new(@org)
      @variant_groups = {}
    end

    def call
      raise ArgumentError, "Map a column to Name first" unless @import.mapping.value?("name")
      seen = {}
      totals = { "quantity" => BigDecimal(0), "value" => BigDecimal(0), "items" => 0, "locations" => Set.new }
      valid = invalid = 0

      @import.rows.find_each(batch_size: 1000) do |row|
        parsed, errors = @parser.parse(row.data)
        action = nil
        if parsed["entry_type"] == "folder"
          action = "folder"
        elsif errors.empty? && (parsed["variant_group"] || parsed["variant_options"]) && (outcome = apply_variant(parsed, errors)) != true
          action = outcome == :leftover ? "skip" : nil
        elsif errors.empty?
          key = item_key(parsed)
          parsed["item_key"] = key
          existing = seen[key] ? nil : find_existing(parsed)
          if existing && !@import.option(:update_existing)
            action = "skip"
            errors << "Already exists (#{existing.name}) — tick “Update items that already exist” to change it"
          else
            action = existing ? "update" : (seen[key] ? "same_item" : "create")
            parsed["existing_item_id"] = existing&.id
          end
          # Which place the row means, said in full: "Warehouse › Shelf A1", or "(new)" when it will be made.
          if parsed["location_path"].present?
            place = @locations.resolve(parsed["location_path"])
            parsed["location_label"] = place.label
            errors << place.error if place.error
          end
          quantity = parsed["quantity"]&.to_d
          if quantity&.positive?
            location_known = parsed["location_path"].present? || @import.option(:default_location_id).present?
            errors << "Choose a default location (or map a Location column) for rows with a quantity" unless location_known
            totals["quantity"] += quantity
            totals["value"] += quantity * (parsed["cost"]&.to_d || 0)
            totals["locations"] << (parsed["location_path"]&.join(" › ") || "default")
          end
          totals["items"] += 1 if action == "create" || action == "update"
          seen[key] = true
        end
        status = errors.empty? ? (action == "skip" ? "skipped" : "valid") : (action == "skip" ? "skipped" : "invalid")
        status == "valid" ? valid += 1 : (invalid += 1 if status == "invalid")
        row.update_columns(parsed:, row_errors: errors, action:, status:, updated_at: Time.current)
      end

      # updated_at says when it was checked (ImportsController#checked_before_changes?), even when nothing else changed.
      @import.update!(status: "validated", valid_count: valid, error_count: invalid, updated_at: Time.current,
                      totals: { "file_quantity" => totals["quantity"].to_s("F"), "file_value" => totals["value"].to_s("F"),
                                "file_items" => totals["items"], "file_locations" => totals["locations"].size })
      @import
    end

    private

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
