module Barcodes
  # Code 128 encoder (ISO/IEC 15417). Uses code set C for even-length digit
  # strings (densest) and code set B otherwise. Returns bar/space module widths
  # so callers can render SVG or PDF. Verified by round-trip decoding (ZXing).
  module Code128
    PATTERNS = %w[
      212222 222122 222221 121223 121322 131222 122213 122312 132212 221213
      221312 231212 112232 122132 122231 113222 123122 123221 223211 221132
      221231 213212 223112 312131 311222 321122 321221 312212 322112 322211
      212123 212321 232121 111323 131123 131321 112313 132113 132311 211313
      231113 231311 112133 112331 132131 113123 113321 133121 313121 211331
      231131 213113 213311 213131 311123 311321 331121 312113 312311 332111
      314111 221411 431111 111224 111422 121124 121421 141122 141221 112214
      112412 122114 122411 142112 142211 241211 221114 413111 241112 134111
      111242 121142 121241 114212 124112 124211 411212 421112 421211 212141
      214121 412121 111143 111341 131141 114113 114311 411113 411311 113141
      114131 311141 411131 211412 211214 211232
    ].freeze
    STOP = "2331112"
    START_B = 104
    START_C = 105
    QUIET_ZONE = 10

    class InvalidInput < ArgumentError; end

    module_function

    # Symbol values including start and checksum (without stop).
    def values(text)
      text = text.to_s
      raise InvalidInput, "Nothing to encode" if text.empty?
      if text.match?(/\A(\d\d)+\z/) && text.length >= 4
        codes = [ START_C ] + text.scan(/\d\d/).map(&:to_i)
      else
        raise InvalidInput, "Code 128 set B supports printable ASCII only" unless text.each_char.all? { |c| c.ord.between?(32, 126) }
        codes = [ START_B ] + text.each_char.map { |c| c.ord - 32 }
      end
      checksum = (codes.first + codes.drop(1).each_with_index.sum { |v, i| v * (i + 1) }) % 103
      codes + [ checksum ]
    end

    # Alternating bar/space widths in modules, starting with a bar.
    def widths(text)
      (values(text).map { |v| PATTERNS.fetch(v) }.join + STOP).chars.map(&:to_i)
    end

    def module_count(text) = widths(text).sum + 2 * QUIET_ZONE

    # [[x, width], ...] of dark bars in module units (quiet zone included).
    def bars(text)
      x = QUIET_ZONE
      widths(text).each_with_index.filter_map do |w, i|
        bar = i.even? ? [ x, w ] : nil
        x += w
        bar
      end
    end

    def svg(text, height: 60, module_width: 2)
      total = module_count(text) * module_width
      rects = bars(text).map { |x, w| %(<rect x="#{x * module_width}" y="0" width="#{w * module_width}" height="#{height}"/>) }.join
      %(<svg xmlns="http://www.w3.org/2000/svg" width="#{total}" height="#{height}" viewBox="0 0 #{total} #{height}" shape-rendering="crispEdges"><rect width="100%" height="100%" fill="#fff"/><g fill="#000">#{rects}</g></svg>)
    end
  end
end
