module Items
  # Items already kept that one being added would repeat (ADR-073), for a warning on Add item as it's filled in: the
  # same name (whatever the capitals, spaces and punctuation), SKU, barcode, vendor's or other part number, or that
  # part number in another item's name ("Oil filter (LF-11355)") or custom fields. Only a warning: a deliberate second
  # item is still saved.
  class Duplicates
    Match = Data.define(:item, :reason)
    LIMIT = 3
    # The same code as another item's SKU, vendor's number, other part number, custom field or bracketed part number,
    # dashes, spaces and capitals aside (one ? per place it's compared).
    SAME_CODE = <<~SQL.squish.freeze
      regexp_replace(lower(items.sku), '[^[:alnum:]]', '', 'g') = ?
      OR regexp_replace(lower(items.vendor_sku), '[^[:alnum:]]', '', 'g') = ?
      OR EXISTS (SELECT 1 FROM unnest(items.part_numbers) part WHERE regexp_replace(lower(part), '[^[:alnum:]]', '', 'g') = ?)
      OR EXISTS (SELECT 1 FROM jsonb_each_text(items.custom_fields) field WHERE regexp_replace(lower(field.value), '[^[:alnum:]]', '', 'g') = ?)
      OR regexp_replace(lower(substring(items.name from '\\(([^()]+)\\)\\s*$')), '[^[:alnum:]]', '', 'g') = ?
    SQL

    def initialize(organization, name: nil, sku: nil, barcode: nil, vendor_sku: nil, part_numbers: nil)
      @organization = organization
      @name = name.to_s.squish
      @barcode = barcode.to_s.strip
      # Every code typed, and a part number in brackets at the end of the name.
      @codes = [ sku, vendor_sku, *part_numbers.to_s.split(/[,;\n]/), @name[/\(([^()]{3,30})\)\z/, 1] ]
                 .map { |code| code.to_s.strip }.reject { |code| self.class.bare(code).length < 3 }.uniq { |code| self.class.bare(code) }.first(10)
    end

    def matches
      @matches ||= (by_name + by_barcode + by_code).uniq { |match| match.item.id }.first(LIMIT)
    end

    def self.normalize(name) = name.to_s.downcase.gsub(/[[:punct:][:space:]]+/, "")

    # A code without its dashes, spaces and capitals: LF-11355, lf 11355 and LF11355 are one part.
    def self.bare(code) = code.to_s.downcase.gsub(/[^[:alnum:]]/, "")

    private

    def items = @organization.items.active.includes(:unit)

    def by_name
      normalized = self.class.normalize(@name)
      return [] if normalized.length < 3
      # The words in order with anything between (the name trigram index finds those), then the same once punctuation
      # and spaces are gone.
      pattern = "%#{@name.scan(/[[:alnum:]]+/).map { |word| Item.sanitize_sql_like(word) }.join('%')}%"
      items.where("items.name ILIKE ?", pattern).where("regexp_replace(lower(items.name), '[[:punct:][:space:]]+', '', 'g') = ?", normalized)
           .order(:name, :id).limit(LIMIT).map { |item| Match.new(item:, reason: "same name") }
    end

    def by_barcode
      return [] if @barcode.empty?
      ids = @organization.item_barcodes.where(lookup_value: Barcodes::Normalizer.lookup_candidates(@barcode)).select(:item_id)
      items.where(id: ids).limit(LIMIT).map { |item| Match.new(item:, reason: "same barcode") }
    end

    def by_code
      @codes.flat_map do |typed|
        code = self.class.bare(typed)
        # The search words narrow it down first, with their index.
        items.where("items.search_vector @@ to_tsquery('simple', ?)", Search.tsquery(Search.words(typed))).where(SAME_CODE, *Array.new(5, code))
             .order(:name, :id).limit(LIMIT).map do |item|
          Match.new(item:, reason: self.class.bare(item.sku) == code ? "same SKU" : "same part number #{typed.upcase}")
        end
      end
    end
  end
end
