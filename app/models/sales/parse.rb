module Sales
  # Reads a till system's "items sold" export (ADR-034): Square, Shopify,
  # Lightspeed, Clover or any CSV/Excel with an item column and a quantity.
  # Items are matched by SKU, then barcode, then exact name (with the
  # variation, so "Classic tee" + "M / Black" finds "Classic tee – M / Black").
  # Rows for the same item and place are added up; negative quantities are
  # returns. Nothing changes stock here.
  class Parse
    class Error < StandardError; end

    COLUMNS = {
      sku: [ "sku", "variant sku", "item sku", "product sku", "product variant sku", "sku code", "item code", "product code" ],
      barcode: [ "barcode", "upc", "ean", "gtin", "variant barcode", "product barcode" ],
      name: [ "item", "item name", "product", "product name", "product title", "title", "name", "description" ],
      variation: [ "variation", "variation name", "variant", "variant name", "variant title", "product variant title", "price point name", "option" ],
      quantity: [ "qty", "quantity", "quantity sold", "qty sold", "units sold", "items sold", "net quantity", "net items sold", "net qty", "sold", "units", "count" ],
      location: [ "location", "location name", "store", "store name", "outlet", "shop", "register location" ]
    }.freeze

    def self.call(**) = new(**).call

    def initialize(organization:, membership:, file:, location:)
      @org, @membership, @file, @location = organization, membership, file, location
      @places = membership.visible_locations.active.to_a
    end

    def call
      raise Error, "Choose a file" if @file.blank?
      headers, rows = Imports::Reader.read(@file, filename: @file.original_filename)
      columns = detect(headers)
      raise Error, "No quantity column found. Name it Quantity, Qty, Units sold or Items sold." unless columns[:quantity]
      raise Error, "No item column found. Include SKU, Barcode or Item name." unless columns.values_at(:sku, :barcode, :name).any?

      totals = Hash.new { |h, k| h[k] = BigDecimal(0) }
      unmatched = []
      rows.each_with_index do |row, i|
        amount = number(row[columns[:quantity]])
        next if amount.nil? || amount.zero?
        what = %i[name variation sku barcode].filter_map { |c| row[columns[c]].presence if columns[c] }.join(" · ")
        item = find_item(row, columns)
        place = columns[:location] && row[columns[:location]].present? ? find_place(row[columns[:location]]) : @location
        problem = if item.nil? then "No item matches"
        elsif place.nil? then columns[:location] && row[columns[:location]].present? ? "No place called “#{row[columns[:location]]}”" : "Choose where these were sold"
        end
        next unmatched << { "row" => i + 2, "what" => what.first(200), "quantity" => amount.to_s("F"), "problem" => problem } if problem
        totals[[ item.id, place.id ]] += amount
      end
      lines = totals.map { |(item_id, location_id), amount| { "item_id" => item_id, "location_id" => location_id, "quantity" => amount.to_s("F") } }
      raise Error, "Nothing in this file matched an item. Check the SKUs or names." if lines.empty? && unmatched.any?
      raise Error, "The file has no quantities sold" if lines.empty?
      @org.sales_imports.create!(user: @membership.user, location: @location, filename: @file.original_filename.to_s.first(200),
                                 lines:, unmatched: unmatched.first(500), checksum: checksum)
    end

    private

    # The same file uploaded again is recognized by this (SalesImport#already_taken).
    def checksum
      @file.respond_to?(:path) && @file.path ? Digest::SHA256.file(@file.path).hexdigest : Digest::SHA256.hexdigest(@file.read.tap { @file.rewind })
    end

    def detect(headers)
      normalized = headers.map { |h| Imports::Fields.normalize(h) }
      COLUMNS.transform_values { |names| names.lazy.filter_map { |n| normalized.index(n) }.first }
    end

    def number(raw)
      text = raw.to_s.strip.delete(",")
      text = "-#{text[1..-2]}" if text.match?(/\A\(.*\)\z/) # (2) is -2 in accounting exports
      Quantity.parse(text.gsub(/[^\d.\-]/, ""))
    end

    def find_item(row, columns)
      items = @org.items.active
      if columns[:sku] && (sku = row[columns[:sku]].presence)
        found = items.find_by("lower(sku) = ?", sku.strip.downcase)
        return found if found
      end
      if columns[:barcode] && (code = row[columns[:barcode]].presence)
        found = @org.item_barcodes.joins(:item).merge(Item.active).find_by(lookup_value: Barcodes::Normalizer.lookup_value(code))&.item
        return found if found
      end
      return nil unless columns[:name] && (name = row[columns[:name]].presence)
      variation = row[columns[:variation]].to_s.strip if columns[:variation]
      candidates = []
      if variation.present? && !variation.casecmp?("regular") && !variation.casecmp?("default title")
        candidates << "#{name.strip}#{Items::Variants::SEPARATOR}#{variation}" << "#{name.strip}#{Items::Variants::SEPARATOR}#{variation.split(/\s*,\s*/).join(' / ')}"
      end
      candidates << name.strip
      candidates.lazy.filter_map { |n| items.find_by("lower(name) = ?", n.downcase) }.first
    end

    def find_place(name)
      wanted = name.to_s.strip.downcase
      @places.find { |l| l.name.downcase == wanted } || @places.find { |l| l.path_name.downcase == wanted }
    end
  end
end
