# Physical inventory counting. See docs/DATA_MODEL.md §Stock counts and
# ADR-013 for the reconciliation model.
module Counts
  class Error < StandardError; end
  class InvalidTransition < Error; end
  class Conflict < Error; end      # e.g. entry for a count that's no longer counting
  class OutOfScope < Error; end
  # A lot-tracked item with no single line to count it on: the counter says
  # which lot (an existing one or a new number), and the entry is sent again.
  class LotNeeded < ArgumentError
    attr_reader :item, :location

    def initialize(message, item:, location:)
      super(message)
      @item, @location = item, location
    end
  end
  class UnresolvedLines < Error; end
end
