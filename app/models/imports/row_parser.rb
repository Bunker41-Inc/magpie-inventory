module Imports
  # Converts one raw row into item attributes using the mapping, collecting
  # every problem instead of stopping at the first.
  class RowParser
    NUMERIC = %w[quantity min_quantity max_quantity reorder_quantity location_min_quantity location_reorder_quantity pack_quantity cost price].freeze
    TRUTHY = /\A(?:y|yes|true|1|x|✓)\z/i

    # A number as typed in a spreadsheet, ready for Quantity.parse: commas
    # between thousands ("1,200", "12,500.75") are dropped, and a decimal comma
    # ("2,5", "1.200,50") becomes a point. One comma before exactly three digits
    # is read as thousands, as North American spreadsheets write it.
    def self.number_text(raw)
      text = raw.to_s.gsub(/[^\d.,\-]/, "")
      if text.include?(",") && text.include?(".")
        text.rindex(",") > text.rindex(".") ? text.delete(".").tr(",", ".") : text.delete(",")
      elsif text.count(",") == 1 && !text.match?(/,\d{3}\z/)
        text.tr(",", ".")
      else
        text.delete(",")
      end
    end

    def initialize(import)
      @import = import
      @mapping = import.mapping
      @custom_fields = import.organization.custom_field_definitions.index_by { |d| d.id.to_s }
    end

    def parse(data)
      values = Hash.new { |h, k| h[k] = nil }
      levels = {}
      @mapping.each do |index, field|
        raw = data[index.to_i].to_s.strip
        next if raw.empty?
        if field.start_with?("location_level_") then levels[field.delete_prefix("location_level_").to_i] = raw
        elsif Fields::REPEATABLE.include?(field) && values[field] then values[field] += ", #{raw}"
        else values[field] = raw
        end
      end
      errors = []
      parsed = { "entry_type" => values["entry_type"].to_s.downcase.presence || "item" }

      parsed["name"] = values["name"].to_s.squeeze(" ").first(190)
      variant_options(values, parsed)
      # A product's later rows may leave the name out (Shopify does): Validate fills it in from the first.
      errors << "Name is missing" if parsed["name"].blank? && !place_row?(parsed) && parsed["variant_group"].blank?

      NUMERIC.each do |key|
        next if values[key].nil?
        number = Quantity.parse(self.class.number_text(values[key]))
        if number.nil? then errors << "#{Fields::ALL[key][:label]} “#{values[key]}” isn't a number"
        elsif number.negative? then errors << "#{Fields::ALL[key][:label]} can't be negative"
        else parsed[key] = number.to_s("F")
        end
      end

      %w[sku unit description notes vendor vendor_sku barcode barcode_2].each { |k| parsed[k] = values[k] if values[k] }
      parsed["tags"] = values["tags"].to_s.split(/[,;|]/).map(&:strip).compact_blank if values["tags"]
      parsed["item_type"] = values["item_type"].to_s.downcase.match?(/equip|tool|asset/) ? "equipment" : "consumable" if values["item_type"]
      parsed["item_type"] = "equipment" if values["is_asset"].to_s.strip.match?(TRUTHY)
      parsed["barcodes"] = values["barcodes"].to_s.split(/[,;|]/).map(&:strip).compact_blank.uniq if values["barcodes"]
      parsed["pack_name"] = values["pack_name"].to_s.squish.first(40) if values["pack_name"]
      parsed["part_numbers"] = values["part_numbers"].to_s.split(/[,;|]/).map(&:strip).compact_blank.uniq.first(20) if values["part_numbers"]

      # A Trakr item can sit in several storage paths ("A > B, C > D"); the first one is where it goes.
      location = @import.source == "trakr" ? values["location"].to_s.split(",").first : values["location"]
      location_parts = split_path(location) + levels.sort.map(&:last)
      parsed["location_path"] = location_parts if location_parts.any?
      parsed["category_path"] = split_path(values["category"]) if values["category"]

      custom = {}
      @mapping.each_value.grep(/\Acustom:/) do |field|
        definition = @custom_fields[field.delete_prefix("custom:")] or next
        raw = values[field] or next
        cast = definition.cast(raw)
        if (message = definition.error_for(cast)) then errors << "#{definition.name} #{message}"
        else custom[definition.key] = cast
        end
      end
      parsed["custom_fields"] = custom if custom.any?
      [ parsed, errors ]
    end

    # Sortly's Entry Type: a Folder row is one of its folders, which become places here.
    def place_row?(parsed) = parsed["entry_type"] == "folder"

    def split_path(value) = value.to_s.split(%r{\s*(?:>|/|›|\\)\s*}).map(&:strip).compact_blank

    # Sizes and colours (ADR-034): option name/value pairs, or Size and Colour
    # columns. Shopify's "Title: Default Title" means a product with no options.
    def variant_options(values, parsed)
      pairs = (1..3).map { |i| [ values["option_#{i}_name"].presence || "Option #{i}", values["option_#{i}_value"] ] }
      pairs += [ [ "Size", values["variant_size"] ], [ "Colour", values["variant_colour"] ] ]
      options = pairs.reject { |_, v| v.blank? || v.to_s.strip.casecmp?("default title") }
                     .to_h { |n, v| [ n.to_s.strip.first(30), v.to_s.strip.first(40) ] }
      parsed["variant_group"] = values["variant_group"].to_s.strip.first(150) if values["variant_group"].present?
      parsed["variant_options"] = options if options.any?
    end
  end
end
