module Imports
  # Target fields and the column headers that map to them automatically.
  # Sortly and Trakr headers are included as synonyms; neither documents its
  # exact export headers in its public help (checked November 2026), so
  # the mapping screen always lets people correct the guesses.
  module Fields
    ALL = {
      "name" => { label: "Name", synonyms: [ "name", "item", "item name", "product", "product name", "entry name", "title", "description short" ] },
      "sku" => { label: "SKU", synonyms: [ "sku", "item number", "part number", "part #", "product code", "sid", "sortly id (sid)", "item code", "variant sku" ] },
      "quantity" => { label: "Quantity", synonyms: [ "quantity", "qty", "on hand", "stock", "count", "quantity on hand", "in stock", "variant inventory qty" ] },
      "unit" => { label: "Unit", synonyms: [ "unit", "units", "uom", "unit of measure" ] },
      "min_quantity" => { label: "Minimum quantity", synonyms: [ "min level", "min", "minimum", "min quantity", "reorder point", "par level", "minimum level", "msl1", "msl 1", "msl", "minimum stock level", "minimum stock level 1" ] },
      "reorder_quantity" => { label: "Reorder quantity", synonyms: [ "reorder quantity", "reorder qty", "order quantity" ] },
      # A location's own minimum (ADR-025), for the row's location.
      "location_min_quantity" => { label: "Minimum at this location", synonyms: [ "location minimum", "minimum at location", "min at location", "location min", "bin minimum", "location reorder point", "location par level" ] },
      "location_reorder_quantity" => { label: "Reorder quantity at this location", synonyms: [ "location reorder quantity", "reorder quantity at location", "location reorder qty" ] },
      "cost" => { label: "Cost", synonyms: [ "cost", "unit cost", "purchase price", "cost price", "cost per item" ] },
      "price" => { label: "Selling price", synonyms: [ "price", "selling price", "retail price", "sale price", "unit price", "variant price" ] },
      "barcode" => { label: "Barcode", synonyms: [ "barcode", "upc", "ean", "gtin", "barcode/qr1-data", "barcode/qr-1", "barcode/qr1", "qr code", "scan code", "variant barcode" ] },
      "barcode_2" => { label: "Second barcode", synonyms: [ "barcode 2", "barcode/qr2-data", "barcode/qr-2", "barcode/qr2", "alternate barcode" ] },
      "barcodes" => { label: "Barcodes (several, comma-separated)", synonyms: [ "barcodes", "barcode list", "all barcodes" ] },
      # How the item comes packed (ADR-026): "Case" with 12. "Each" with 1 is the item itself and is skipped.
      "pack_name" => { label: "Pack name (e.g. Case)", synonyms: [ "count type", "count type method", "pack", "pack name", "case name" ] },
      "pack_quantity" => { label: "Units per pack", synonyms: [ "count type quantity", "count type qty", "quantity per unit", "units per pack", "pack size", "pack quantity", "case quantity", "case size", "units per case", "qty per case" ] },
      "description" => { label: "Description", synonyms: [ "description", "details", "long description" ] },
      "notes" => { label: "Notes", synonyms: [ "notes", "note", "comments", "memo" ] },
      "tags" => { label: "Tags", synonyms: [ "tags", "tag", "labels", "keywords" ] },
      # Sortly calls them folders, so a Folder column means the same thing.
      "category" => { label: "Category (path)", synonyms: [ "category", "category path", "categories", "folder", "folder path", "path", "group", "class", "type" ] },
      "location" => { label: "Location (path)", synonyms: [ "location", "bin", "shelf", "warehouse", "storage location", "primary folder", "folder name", "storage path", "storage paths", "product storage" ] },
      "vendor" => { label: "Vendor", synonyms: [ "vendor", "supplier", "manufacturer", "brand" ] },
      "vendor_sku" => { label: "Vendor part number", synonyms: [ "vendor sku", "supplier sku", "mpn", "manufacturer part number" ] },
      "part_numbers" => { label: "Other part numbers (comma-separated)", synonyms: [ "other part numbers", "alternate part numbers", "alt part numbers", "interchange", "interchange numbers", "oem number", "oem part number", "oem #", "cross reference", "superseded by", "supersedes" ] },
      "item_type" => { label: "Type (stocked / equipment)", synonyms: [ "item type", "kind" ] },
      "is_asset" => { label: "Is equipment (yes / no)", synonyms: [ "is asset", "asset", "is equipment" ] },
      "entry_type" => { label: "Row type (Item / Folder)", synonyms: [ "entry type" ] },
      # Sizes and colours (ADR-034): rows of one product share this; Shopify's product export calls it Handle.
      "variant_group" => { label: "Product (groups sizes and colours)", synonyms: [ "handle", "product handle", "parent", "parent sku", "style", "style number", "style #", "style code", "item group", "product group", "variant of" ] },
      "option_1_name" => { label: "Option 1 name (e.g. Size)", synonyms: [ "option1 name", "option 1 name", "variant option 1 name" ] },
      "option_1_value" => { label: "Option 1 value (e.g. M)", synonyms: [ "option1 value", "option 1 value", "variant option 1 value" ] },
      "option_2_name" => { label: "Option 2 name (e.g. Colour)", synonyms: [ "option2 name", "option 2 name", "variant option 2 name" ] },
      "option_2_value" => { label: "Option 2 value (e.g. Black)", synonyms: [ "option2 value", "option 2 value", "variant option 2 value" ] },
      "option_3_name" => { label: "Option 3 name", synonyms: [ "option3 name", "option 3 name" ] },
      "option_3_value" => { label: "Option 3 value", synonyms: [ "option3 value", "option 3 value" ] },
      "variant_size" => { label: "Size", synonyms: [ "size", "shoe size", "variant size" ] },
      "variant_colour" => { label: "Colour", synonyms: [ "colour", "color", "variant colour", "variant color" ] }
    }.freeze

    SORTLY_SUBFOLDER = /\Asubfolder[- ]?level ?(\d+)\z/i

    module_function

    def normalize(header) = header.to_s.strip.downcase.gsub(/[_\s]+/, " ").sub(/\s*\*\z/, "")

    # When no synonym matches exactly: the words a header is built from. Real
    # spreadsheets say "Qty On Hand", "Reorder At", "Part No." and "Unit Cost ($)",
    # and leaving those on Ignore imports everything with no stock. Checked in
    # order; a field already taken is skipped, and people can still correct it.
    PATTERNS = [
      [ "reorder_quantity", /\A(re)?order (qty|quantity|amount)|\Aorder (qty|quantity)|\bqty to (re)?order\b/ ],
      [ "min_quantity", /\breorder (at|point|level|trigger)\b|\bmin(imum)?\b|\bpar\b|\bsafety stock\b/ ],
      [ "pack_quantity", /\b(per|in a) (case|pack|box)\b|\b(case|pack|box) (qty|quantity|size)\b/ ],
      [ "quantity", /\b(qty|quantity|on hand|in stock|stock on hand|soh|count(ed)?|balance)\b/ ],
      [ "sku", /\b(sku|part (no|num|number|#)|item (no|num|number|#)|product (code|no|number)|code)\b/ ],
      [ "cost", /\b(unit cost|cost( each| per)?|purchase price|buy price)\b/ ],
      [ "price", /\b(sell(ing)? price|retail|sale price|unit price)\b/ ],
      [ "location", /\b(bin|shelf|location|storage|warehouse|place)\b/ ],
      [ "vendor", /\b(supplier|vendor|distributor)\b/ ],
      [ "barcode", /\b(barcode|upc|ean|gtin)\b/ ]
    ].freeze

    # => { "0" => "name", "3" => "quantity", ... }
    def auto_map(headers, custom_fields: [])
      mapping = {}
      taken = Set.new
      normalized = headers.map { |header| normalize(header) }
      normalized.each_with_index do |h, index|
        next if h.empty?
        if (field = ALL.find { |key, meta| !taken.include?(key) && meta[:synonyms].include?(h) }&.first)
          mapping[index.to_s] = field
          taken << field
        elsif h.match?(SORTLY_SUBFOLDER)
          mapping[index.to_s] = "location_level_#{h[SORTLY_SUBFOLDER, 1]}"
        elsif (cf = custom_fields.find { |d| normalize(d.name) == h })
          mapping[index.to_s] = "custom:#{cf.id}"
        end
      end
      # Second pass, for headers still unmatched: by the words in them.
      words = normalized.map { |h| h.delete(".():$").squeeze(" ").strip }
      words.each_with_index do |h, index|
        next if h.empty? || mapping.key?(index.to_s)
        field = PATTERNS.find { |key, pattern| !taken.include?(key) && h.match?(pattern) }&.first or next
        mapping[index.to_s] = field
        taken << field
      end
      # Every import needs a name. With no Name column, the description is what a
      # spreadsheet uses to say what the thing is.
      unless taken.include?("name")
        index = words.index { |h| h.match?(/\b(description|desc|item|product|title)\b/) }
        mapping[index.to_s] = "name" if index && [ nil, "description" ].include?(mapping[index.to_s])
      end
      mapping
    end

    def sortly?(headers) = headers.map { |h| normalize(h) }.intersect?([ "entry name", "sortly id (sid)", "primary folder", "min level" ])

    TRAKR_HEADERS = [ "count type", "count type quantity", "storage paths", "msl1", "msl2", "is asset", "asset number" ].freeze
    def trakr?(headers) = (headers.map { |h| normalize(h) } & TRAKR_HEADERS).size >= 2

    def options_for_select(custom_fields)
      ALL.map { |key, meta| [ meta[:label], key ] } +
        (1..5).map { |n| [ "Sub-location level #{n}", "location_level_#{n}" ] } +
        custom_fields.map { |d| [ "Custom field: #{d.name}", "custom:#{d.id}" ] }
    end
  end
end
