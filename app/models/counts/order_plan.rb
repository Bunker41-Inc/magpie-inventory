module Counts
  # From a finished count to an order (ADR-028): the reorder suggestions, and
  # moves before buying, for what the count covered, next to what was counted.
  # A location's minimum is covered when the count counted the item there or
  # somewhere inside it; the organization-wide minimum when it counted the item
  # at all. The suggestions themselves are Purchasing::ReorderSuggestions, so
  # they match *What to reorder*.
  class OrderPlan
    Line = Data.define(:suggestion, :counted) do
      delegate :item, :location, :vendor, :key, to: :suggestion
    end

    attr_reader :count

    def initialize(count, membership:, moves: true)
      @count = count
      @reorder = Purchasing::ReorderSuggestions.new(count.organization, membership:, moves:)
    end

    def lines
      @lines ||= @reorder.call.filter_map do |suggestion|
        counted = counted_for(suggestion.item.id, suggestion.location)
        Line.new(suggestion:, counted:) if counted
      end
    end

    # [[vendor or nil, lines]], vendors by name, items without a vendor last.
    def by_vendor
      lines.group_by(&:vendor).sort_by { |vendor, _| [ vendor ? 0 : 1, vendor&.name.to_s.downcase ] }
    end

    def moves = @reorder.moves.select { |move| counted_for(move.item.id, move.to) }

    def create_drafts!(actor:, keys:)
      @reorder.create_drafts!(actor:, keys: Array(keys).map(&:to_s) & lines.map(&:key), stock_count: count)
    end

    private

    # What the count counted of an item at a location and inside it (anywhere
    # without a location), or nil if it didn't count it there.
    def counted_for(item_id, location)
      found = counted_lines[item_id].to_a.select { |line| location.nil? || line.location_id == location.id || line.location.ancestor_ids.include?(location.id) }
      found.sum(&:counted_quantity) if found.any?
    end

    def counted_lines
      @counted_lines ||= count.lines.where(status: "counted").includes(:location).group_by(&:item_id)
    end
  end
end
