module Imports
  module Sales
    # Checks a sales import (ADR-034, ADR-068): a till system's "items sold" export (Square, Shopify, Lightspeed,
    # Clover) or any CSV/Excel with an item column and how many sold or were used. Items are matched by SKU, then
    # barcode, then exact name (with the variation, so "Classic tee" + "M / Black" finds "Classic tee – M / Black").
    # Rows for the same item and place are added up into one line (Lines); negative quantities are returns. A row
    # that can't be used says why. Nothing changes stock here.
    class Parse
      # The headings each field is recognized by when the file is uploaded (Imports::Ingest); the mapping screen lets
      # people correct the guesses.
      COLUMNS = {
        sku: [ "sku", "variant sku", "item sku", "product sku", "product variant sku", "sku code", "item code", "product code" ],
        barcode: [ "barcode", "upc", "ean", "gtin", "variant barcode", "product barcode" ],
        name: [ "item", "item name", "product", "product name", "product title", "title", "name", "description" ],
        variation: [ "variation", "variation name", "variant", "variant name", "variant title", "product variant title", "price point name", "option" ],
        quantity: [ "qty", "quantity", "quantity sold", "qty sold", "units sold", "items sold", "net quantity", "net items sold", "net qty", "sold", "units", "count", "used", "quantity used", "qty used" ],
        location: [ "location", "location name", "store", "store name", "outlet", "shop", "register location" ],
        date: [ "date", "day", "sale date", "sales date", "date sold", "sold on", "transaction date", "order date" ]
      }.freeze

      LABELS = {
        sku: "SKU", barcode: "Barcode", name: "Item name", variation: "Variation (size, colour)",
        quantity: "Quantity sold or used", location: "Location (where it sold)", date: "Date"
      }.freeze

      # => { "0" => "date", "1" => "name", "3" => "quantity", ... }
      def self.auto_map(headers)
        normalized = headers.map { |h| Imports::Fields.normalize(h) }
        COLUMNS.filter_map { |field, names| (index = names.lazy.filter_map { |n| normalized.index(n) }.first) && [ index.to_s, field.to_s ] }.to_h
      end

      def self.options_for_select = LABELS.map { |key, label| [ label, key.to_s ] }

      def self.call(import) = new(import).call

      def initialize(import)
        @import, @org = import, import.organization
        membership = import.user.membership_for(@org)
        @places = membership ? membership.visible_locations.active.to_a : []
        # "Sold at": the place for rows without one of their own.
        @location = @places.find { |l| l.id.to_s == import.option(:default_location_id).to_s }
        @columns = import.mapping.each_with_object({}) { |(index, field), columns| columns[field.to_sym] ||= index.to_i }
      end

      def call
        raise ArgumentError, "Map a column to Quantity sold or used first" unless @columns[:quantity]
        raise ArgumentError, "Map a column to SKU, Barcode or Item name, so rows can be matched to items" unless @columns.values_at(:sku, :barcode, :name).any?

        columns = @columns
        valid = invalid = 0
        dates = []
        @import.rows.find_each(batch_size: 1000) do |import_row|
          row = import_row.data
          amount = number(row[columns[:quantity]])
          if amount.nil? || amount.zero?
            import_row.update_columns(parsed: {}, row_errors: [], action: nil, item_id: nil, status: "skipped", updated_at: Time.current)
            next
          end
          what = %i[name variation sku barcode].filter_map { |c| row[columns[c]].presence if columns[c] }.join(" · ")
          item = find_item(row, columns)
          place = columns[:location] && row[columns[:location]].present? ? find_place(row[columns[:location]]) : @location
          problem = if item.nil? then "No item matches"
          elsif place.nil? then columns[:location] && row[columns[:location]].present? ? "No place called “#{row[columns[:location]]}”" : "Choose where these were sold"
          end
          dates << date(row[columns[:date]]) if columns[:date] && row[columns[:date]].present?
          parsed = { "what" => what.first(200), "quantity" => amount.to_s("F") }
          if problem
            invalid += 1
            import_row.update_columns(parsed:, row_errors: [ problem ], action: nil, item_id: nil, status: "invalid", updated_at: Time.current)
          else
            valid += 1
            import_row.update_columns(parsed: parsed.merge("location_id" => place.id), row_errors: [], action: nil, item_id: item.id, status: "valid", updated_at: Time.current)
          end
        end

        # updated_at says when it was checked (ImportsController#checked_before_changes?), even when nothing else changed.
        @import.update!(status: "validated", valid_count: valid, error_count: invalid, updated_at: Time.current, totals: dates_covered(dates))
        @import
      end

      private

      # The first and last day the file's dates name, when every one of them can only mean one day.
      def dates_covered(dates)
        return {} if dates.empty? || dates.include?(nil)
        { "first_date" => dates.min.iso8601, "last_date" => dates.max.iso8601 }
      end

      # ISO dates (an Excel file's dates arrive as these), a month in words, or day and month either way round when
      # one of them is over 12. 03/04/2026 could be either, so it's nil.
      def date(raw)
        text = raw.to_s.strip
        return Date.iso8601(text.first(10)) if text.match?(/\A\d{4}-\d{2}-\d{2}/)
        if (parts = text.match(%r{\A(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})\b}))
          first, second, year = parts.captures.map(&:to_i)
          return Date.new(year, second, first) if first > 12
          return Date.new(year, first, second) if second > 12
          return nil
        end
        Date.parse(text) if text.match?(/[a-z]{3}/i)
      rescue Date::Error
        nil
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
end
