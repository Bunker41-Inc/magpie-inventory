module Locations
  # What to call a place, and the order places go in (ADR-073). Shelves and bins repeat their names ("Shelf B" in
  # twenty aisles), so a place is named by its path: in full ("Stores › Aisle 01 › Shelf B") where places are chosen,
  # or by the shortest end of the path no other place shares ("Aisle 01 › Shelf B"; "Receiving" when there's one) in
  # messages and lists. One query for the organization's places, archived ones included.
  class Labels
    SEPARATOR = " › ".freeze

    # Location.ordered's magpie_natural_key, for places already loaded: numbers count up, so "Aisle 2" is before
    # "Aisle 10".
    def self.natural_key(name)
      name.to_s.scan(/\d+|\D+/).map { |part| part.match?(/\A\d/) ? format("%03d%s", part.sub(/\A0+/, "").length, part.sub(/\A0+/, "")) : part.downcase }.join
    end

    def initialize(organization)
      @rows = organization.locations.pluck(:id, :name, :ancestor_ids, :position).to_h { |id, *rest| [ id, rest ] }
    end

    def full(location) = path(location).join(SEPARATOR)

    def short(location)
      names = path(location)
      tail = (1...names.size).map { |n| names.last(n) }.find { |candidate| tails[candidate.map(&:downcase)] == 1 }
      (tail || names).join(SEPARATOR)
    end

    # Places in Location.ordered's order (each place, then the places inside it), or records by their place.
    def sort(records, &place)
      records.sort_by do |record|
        location = place ? place.call(record) : record
        [ [ *location.ancestor_ids, location.id ].map { |id| (row = @rows[id]) ? [ row[2].to_i, self.class.natural_key(row[0]) ] : [ 0, "" ] }, location.id ]
      end
    end

    private

    # A place made since the names were read is called by its own name.
    def path(location)
      return [ location.name ] unless @rows.key?(location.id)
      [ *location.ancestor_ids, location.id ].filter_map { |id| @rows[id]&.first }
    end

    # How many places end with each run of names: { ["shelf b"] => 20, ["aisle 01", "shelf b"] => 1, … }.
    def tails
      @tails ||= @rows.each_with_object(Hash.new(0)) do |(id, (_, ancestors, _)), counts|
        names = [ *ancestors, id ].filter_map { |i| @rows[i]&.first&.downcase }
        (1..names.size).each { |n| counts[names.last(n)] += 1 }
      end
    end
  end
end
