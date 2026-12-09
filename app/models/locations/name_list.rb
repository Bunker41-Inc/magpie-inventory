module Locations
  # The names typed under "Adding several", one per line, with ranges spelled out (ADR-073): "Bin 1-12" is Bin 1 to
  # Bin 12, "Bin 01-12" keeps the zeros, "A1-A12" is A1 to A12, "Shelf A-F" is Shelf A to Shelf F, and "Aisle 1-3
  # Shelf A-B" is every pair. location_kind_controller.js previews the same before saving.
  class NameList
    MAX = 200
    DASH = "\\s*[-\u2013\u2014]\\s*".freeze
    # A run of digits to another, either with the same letters before both (A1-A12); or one letter to another (A-F).
    RANGE = /([A-Za-z]*)(\d+)#{DASH}\1(\d+)|([A-Za-z])#{DASH}([A-Za-z])(?![A-Za-z0-9])/

    attr_reader :names, :error

    def initialize(text)
      @names = []
      text.to_s.lines.map(&:squish).compact_blank.each do |line|
        parts = self.class.parts(line)
        count = parts.map { |part| self.class.size(part) }.inject(1, :*)
        if @names.size + count > MAX
          @error = "That's #{ActiveSupport::NumberHelper.number_to_delimited(@names.size + count)} places. Add up to #{MAX} at a time."
          @names = []
          return
        end
        @names.concat(parts.map { |part| Array(part) }.inject([ "" ]) { |names, choices| names.product(choices).map(&:join) })
      end
      @names.uniq!
    end

    # How many names a part makes: a range too long to spell out is only its length.
    def self.size(part) = part.is_a?(Integer) ? part : Array(part).size

    # The line as text and ranges: "Bin 1-3" is ["Bin ", ["1", "2", "3"]]. Not a range ("Shelf 3-3", "a-B"): as typed.
    def self.parts(line)
      parts = []
      position = 0
      while (match = RANGE.match(line, position))
        start = match.begin(0)
        before = start.positive? ? line[start - 1] : ""
        if match[2] ? before.match?(/\d/) : before.match?(/[A-Za-z0-9]/)
          parts << line[position..start] # not the start of a range ("Walk-in"): keep looking after it
          position = start + 1
          next
        end
        parts << line[position...start]
        range = match[2] ? numbers(match[1], match[2], match[3]) : letters(match[4], match[5])
        parts << (range || match[0])
        position = match.end(0)
      end
      parts << line[position..]
      parts.reject { |part| part == "" }
    end

    # From one number to another, either way, keeping zeros in front ("01-12" is 01 to 12); only how many when that's
    # more than can be added.
    def self.numbers(prefix, from, to)
      first, last = from.to_i, to.to_i
      return nil if first == last
      return (last - first).abs + 1 if (last - first).abs >= MAX
      width = [ from, to ].select { |n| n.length > 1 && n.start_with?("0") }.map(&:length).max || 0
      (first < last ? first.upto(last) : first.downto(last)).map { |n| "#{prefix}#{n.to_s.rjust(width, '0')}" }
    end

    # From one letter to another, either way, both capitals or both small.
    def self.letters(from, to)
      return nil if from == to || (from.match?(/[A-Z]/) != to.match?(/[A-Z]/))
      from < to ? (from..to).to_a : (to..from).to_a.reverse
    end
  end
end
