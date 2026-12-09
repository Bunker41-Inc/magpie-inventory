module Locations
  # The places offered where someone picks one for an item on a stock screen (Use, Waste, Move, Update stock, Check out
  # and in, receiving; ADR-075): the places holding the item first, with how much, then the places this person used
  # lately (StockHabits), then the rest in tree order. And the place to start on, so the right one is usually already
  # chosen. `places` are the ones this person may use, in Location.ordered's order.
  class Choices
    GROUPS = %i[holding recent other].freeze

    attr_reader :item

    def initialize(places:, habits:, item: nil)
      @places = places.to_a
      @habits = habits
      @item = item
    end

    # { location_id => quantity } of the item at these places, where there's some (every lot together).
    def stock
      @stock ||= if @item
        StockLevel.where(organization_id: @item.organization_id, item_id: @item.id, location_id: @places.map(&:id))
                  .where("quantity > 0").group(:location_id).sum(:quantity)
      else
        {}
      end
    end

    def quantity(place) = stock.fetch(place.id, 0)

    # [[:holding, places], [:recent, places], [:other, places]], leaving out empty groups and `except` (Move's To leaves
    # out where it's coming from). `holding_only`: just where it is (Move's From).
    def groups(except: nil, holding_only: false)
      places = except ? @places.reject { |place| place.id == except.id } : @places
      holding = places.select { |place| stock.key?(place.id) }
      return [ [ :holding, holding ] ] if holding_only
      rest = places - holding
      by_id = rest.index_by(&:id)
      recent = @habits.recent_place_ids.filter_map { |id| by_id[id] }
      [ [ :holding, holding ], [ :recent, recent ], [ :other, rest - recent ] ].reject { |_, list| list.empty? }
    end

    # Where taking it starts: where this person last took it from, if there's still some there; else the place with
    # some that they used most recently (a technician's van); else where most of it is. Nil when there's none.
    def default_from
      return nil if stock.empty?
      by_id = @places.index_by(&:id)
      last = @habits.last_taken_from(@item)
      return by_id[last] if last && stock.key?(last)
      recent = @habits.recent_place_ids.find { |id| stock.key?(id) }
      by_id[recent || stock.max_by { |_, quantity| quantity }.first]
    end

    # Where moving starts going to: where this person last moved something to, unless that's where it's coming from.
    def default_destination(except: nil)
      id = @habits.last_destination_id
      @places.find { |place| place.id == id && place.id != except&.id }
    end
  end
end
