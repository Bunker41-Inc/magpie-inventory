module Barcodes
  # Resolves a scanned or typed value to an item, serial unit or location
  # within ONE organization. Scanned values are untrusted: a URL printed in a
  # QR code is reduced to its code and still resolved only inside the current
  # organization, and only to records the membership may see.
  class Resolver
    Result = Data.define(:status, :kind, :record, :item, :value, :lookup_value, :pack) do
      def found? = status == :found
      def unknown? = status == :unknown
    end

    LABEL_URL = %r{/s/([0-9A-Z]{10})\b}i
    ITEM_CODE = /\AI[0-9A-HJKMNP-TV-Z]{9}\z/
    LOCATION_CODE = /\AL[0-9A-HJKMNP-TV-Z]{9}\z/

    def self.call(**) = new(**).call

    def initialize(organization:, membership:, value:, symbology: nil)
      @organization, @membership = organization, membership
      @raw = Normalizer.clean(value)
      @symbology = symbology
    end

    def call
      return result(:invalid) if @raw.empty?
      code = extract_code(@raw)

      if code.match?(ITEM_CODE) && (item = items.find_by(code:))
        return result(:found, :item, item, item)
      end
      if code.match?(LOCATION_CODE) && (location = @organization.locations.active.find_by(code:))
        return @membership.location_permitted?(location) ? result(:found, :location, location) : result(:unknown)
      end

      candidates = Normalizer.lookup_candidates(@raw, symbology: @symbology)
      if (barcode = @organization.item_barcodes.joins(:item).merge(Item.active).includes(:item, :item_pack).find_by(lookup_value: candidates))
        return result(:found, :item, barcode.item, barcode.item, pack: barcode.item_pack) # a pack's barcode counts the pack (ADR-026)
      end
      if (unit = @organization.item_units.joins(:item).merge(Item.active).includes(:item).find_by("lower(item_units.serial_number) = ?", @raw.downcase))
        return result(:found, :unit, unit, unit.item)
      end
      if (item = items.find_by("lower(sku) = ?", @raw.downcase))
        return result(:found, :item, item, item)
      end
      result(:unknown)
    end

    private

    def items = @organization.items.active

    def extract_code(value)
      if (match = value.match(LABEL_URL))
        PublicCode.normalize(match[1])
      else
        PublicCode.normalize(value)
      end
    end

    def result(status, kind = nil, record = nil, item = nil, pack: nil)
      Result.new(status:, kind:, record:, item:, value: @raw, lookup_value: Normalizer.lookup_value(@raw, symbology: @symbology), pack:)
    end
  end
end
