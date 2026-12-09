# The shopping list (ADR-080), for a business that buys at the shop rather than ordering from vendors: purchase orders
# off, a café or a salon. What's low or out (ADR-074: at or below a minimum, for all locations or one, as Home counts
# it) and how much to buy: its Usually reorder amount, else about 4 weeks' use when it's used often enough to tell
# (Inventory::Forecast, ADR-078, as What to reorder does), or enough to be back above the minimum (at the minimum is
# still low) if that's more, in whole units. Grouped by
# vendor, the store it comes from. A place's own minimum is bought for that place; the item's minimum for all
# locations counts what those will bring, and goes where most of it is (else where this person last worked, else the
# first place they can add stock to).
class ShoppingList
  Line = Data.define(:item, :location, :minimum, :on_hand, :quantity, :destination) do
    # A place's minimum and the item's own are separate lines: "12-" is the item, "12-4" for place 4.
    def key = "#{item.id}-#{location&.id}"
    def vendor = item.vendor
    def out? = on_hand <= 0
  end

  # `places`: where this person can add stock, in Location.ordered's order.
  def initialize(organization, membership:, places:, habits: nil)
    @org, @membership, @places = organization, membership, places.to_a
    @habits = habits || StockHabits.new(membership)
  end

  def lines
    @lines ||= begin
      for_places = place_lines
      planned = for_places.group_by { |line| line.item.id }.transform_values { |list| list.sum(&:quantity) }
      (for_places + item_lines(planned)).sort_by { |line| [ line.item.name.downcase, line.item.id, line.location ? 1 : 0 ] }
    end
  end

  def empty? = lines.empty?

  # [[vendor or nil, lines]], vendors by name, items without one last.
  def by_vendor
    lines.group_by(&:vendor).sort_by { |vendor, _| [ vendor ? 0 : 1, vendor&.name.to_s.downcase, vendor&.id.to_i ] }
  end

  def find(key) = lines.find { |line| line.key == key }

  private

  def place_lines
    levels = @org.reorder_levels.current.below_minimum.with_on_hand.visible_to(@membership)
                 .includes(:location, item: %i[vendor unit]).to_a
    rates = daily_rates(levels.reject(&:reorder_quantity))
    levels.filter_map do |level|
      next unless @places.any? { |place| place.id == level.location_id }
      on_hand = level.on_hand.to_d
      Line.new(item: level.item, location: level.location, minimum: level.min_quantity, on_hand:,
               quantity: amount(usual(level.reorder_quantity, level.item, rates[[ level.item_id, level.location_id ]]), level.min_quantity - on_hand),
               destination: level.location)
    end
  end

  def item_lines(planned)
    items = @org.items.active.low_stock.includes(:vendor, :unit).to_a
    homes = homes_for(items)
    rates = daily_rates(items.reject(&:reorder_quantity), whole: true)
    items.filter_map do |item|
      coming = planned[item.id] || 0
      shortfall = item.min_quantity - (item.quantity_on_hand + coming)
      next if shortfall.negative?
      destination = homes[item.id]
      next unless destination
      Line.new(item:, location: nil, minimum: item.min_quantity, on_hand: item.quantity_on_hand,
               quantity: amount(usual(item.reorder_quantity, item, rates[[ item.id, nil ]]), shortfall), destination:)
    end
  end

  # Usually reorder, else about 4 weeks' use at the rate it's used (none without enough history).
  def usual(reorder, item, rate) = reorder || (rate && Inventory::Forecast.reorder_for(item, rate))

  # { [item id, location id or nil] => daily rate } for what has enough history: each item's own rate (whole), or its
  # rate at each place with a minimum.
  def daily_rates(records, whole: false)
    return {} if records.empty?
    item_ids = records.map { |r| r.is_a?(Item) ? r.id : r.item_id }.uniq
    location_ids = whole ? nil : records.map(&:location_id).uniq
    UsageRate.where(organization_id: @org.id, item_id: item_ids, location_id: location_ids).known
             .pluck(:item_id, :location_id, :daily_rate).to_h { |item_id, location_id, rate| [ [ item_id, location_id ], rate ] }
  end

  # Usually reorder, or the whole units that bring it back above the minimum (2 of a minimum of 6: 5), if that's more.
  def amount(reorder, shortfall) = [ reorder || 0, shortfall.floor + 1 ].max.to_d

  # Where each item goes: where most of it is among these places, else this person's latest place, else the first.
  def homes_for(items)
    return {} if items.empty? || @places.empty?
    by_id = @places.index_by(&:id)
    most = StockLevel.where(organization_id: @org.id, item_id: items.map(&:id), location_id: by_id.keys).where("quantity > 0")
                     .group(:item_id, :location_id).sum(:quantity)
                     .group_by { |(item_id, _), _| item_id }
                     .transform_values { |list| list.max_by { |(_, location_id), quantity| [ quantity, -location_id ] }.first.last }
    fallback = by_id[@habits.recent_place_ids.find { |id| by_id.key?(id) }] || @places.first
    items.to_h { |item| [ item.id, by_id[most[item.id]] || fallback ] }
  end
end
