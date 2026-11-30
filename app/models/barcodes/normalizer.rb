module Barcodes
  # Normalizes scanned or typed barcode values for lookup.
  #
  # * Control characters (GS1 FNC1/GS separators, scanner suffixes) and
  #   surrounding whitespace are removed.
  # * GTIN-family values (EAN-8, UPC-A, EAN-13, GTIN-14) with a valid check digit
  #   are zero-padded to 14 digits, so a UPC-A label and its EAN-13 form match.
  # * UPC-E is expanded to UPC-A when the symbology is known to be UPC-E (an
  #   8-digit value is otherwise ambiguous with EAN-8; lookups try both).
  # * Everything else is matched exactly (QR/Code 128 contents are case-sensitive).
  module Normalizer
    MAX_LENGTH = 512

    module_function

    def clean(raw)
      raw.to_s.gsub(/[[:cntrl:]]/, "").strip.first(MAX_LENGTH)
    end

    def lookup_value(raw, symbology: nil)
      value = clean(raw)
      return value if value.empty?
      if symbology.to_s.downcase.delete("_-") == "upce" && (expanded = upc_e_to_upc_a(value))
        value = expanded
      end
      gtin?(value) ? value.rjust(14, "0") : value
    end

    # All plausible lookup values for an unhinted scan.
    def lookup_candidates(raw, symbology: nil)
      value = clean(raw)
      candidates = [ lookup_value(value, symbology:) ]
      if symbology.blank? && value.match?(/\A\d{8}\z/) && (expanded = upc_e_to_upc_a(value))
        candidates << lookup_value(expanded)
      end
      candidates << value
      candidates.uniq.reject(&:empty?)
    end

    def gtin?(value)
      value.match?(/\A\d+\z/) && [ 8, 12, 13, 14 ].include?(value.length) && valid_check_digit?(value)
    end

    def valid_check_digit?(digits)
      body = digits[0..-2].chars.map(&:to_i).reverse
      sum = body.each_with_index.sum { |d, i| i.even? ? d * 3 : d }
      (10 - sum % 10) % 10 == digits[-1].to_i
    end

    # UPC-E (8 digits: number system 0/1, 6 data digits, check digit) → UPC-A.
    def upc_e_to_upc_a(value)
      return nil unless value.match?(/\A[01]\d{7}\z/)
      ns = value[0]
      d = value[1, 6]
      check = value[7]
      manufacturer, product =
        case d[5]
        when "0", "1", "2" then [ "#{d[0, 2]}#{d[5]}00", "00#{d[2, 3]}" ]
        when "3" then [ "#{d[0, 3]}00", "000#{d[3, 2]}" ]
        when "4" then [ "#{d[0, 4]}0", "0000#{d[4]}" ]
        else [ d[0, 5], "0000#{d[5]}" ]
        end
      upc_a = "#{ns}#{manufacturer}#{product}#{check}"
      valid_check_digit?(upc_a) ? upc_a : nil
    end
  end
end
