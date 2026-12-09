require "test_helper"

# How fast items are used and how long they last (Inventory::Forecast, UsageRate, ADR-078): what counts as usage,
# recent weeks weighing more, too little history saying nothing, places with their own minimum, seasonality, the
# suggested minimum, and what runs out before more can arrive.
class ForecastTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @now = Time.current # one clock reading: every backdated use and every refresh is relative to it
    @shop = create_location(@org, name: "Shop")
    @gloves = item("Gloves")
    stock!(@gloves, @shop, 500, actor: @owner)
  end

  # An item whose records start `days` ago (rates count history from an item's first record).
  def item(name, days: 120, **attrs)
    create_item(@org, name:, **attrs).tap { |i| i.update_columns(created_at: @now - days.days) }
  end

  def at(days_ago, &) = at_clock(@now - days_ago.days, &)

  def use(item, quantity, days_ago:, reason: "usage", location: @shop, kind: "adjustment")
    at(days_ago) { post_stock(@org, @owner, ledger_line(item, location, -quantity, reason), kind:) }
  end

  def refresh!(item_ids: nil, now: @now) = Inventory::Forecast.refresh!(@org, item_ids:, now:)
  def rate(item, location: nil) = UsageRate.find_by(organization: @org, item:, location:)
  def forecast = Inventory::Forecast.new(@org, now: @now)

  test "a steady rate comes out as itself, whatever the history" do
    (1..30).each { |n| use(@gloves, 6, days_ago: (n * 3) - 1) } # 2 a day for 90 days
    young = item("Young")
    stock!(young, @shop, 100, actor: @owner)
    young.update_columns(created_at: @now - 30.days)
    (1..10).each { |n| use(young, 6, days_ago: (n * 3) - 1) } # 2 a day for its 30 days
    refresh!
    found = rate(@gloves)
    assert_in_delta 2, found.daily_rate, 0.1
    assert_equal [ 180, 30, 90 ], [ found.used, found.uses, found.history_days ]
    assert found.known?
    assert_in_delta 2, rate(young).daily_rate, 0.1
    assert_equal 30, rate(young).history_days
  end

  test "usage is what's used, picked, thrown out, damaged or lost for good; counts, corrections, moves and deliveries aren't" do
    van = create_location(@org, name: "Van")
    use(@gloves, 2, days_ago: 20)
    use(@gloves, 3, days_ago: 15, reason: "damage")
    use(@gloves, 1, days_ago: 10, reason: "spoiled")
    at(5) { old_pick!(@org, @user, @gloves, @shop, 4) }
    use(@gloves, 9, days_ago: 12, reason: "correction")
    use(@gloves, 7, days_ago: 11, reason: "count_adjustment", kind: "count")
    at(9) { post_stock(@org, @owner, [ ledger_line(@gloves, @shop, -6, "transfer_out"), ledger_line(@gloves, van, 6, "transfer_in") ], kind: "transfer") }
    at(8) { post_stock(@org, @owner, ledger_line(@gloves, @shop, 40, "receipt"), kind: "receipt") }
    at(7) { post_stock(@org, @owner, ledger_line(@gloves, @shop, 5, "found")) }
    refresh!
    assert_equal [ 10, 4 ], [ rate(@gloves).used.to_i, rate(@gloves).uses ]
  end

  test "stock brought back counts against usage; a check-in doesn't, and something undone isn't usage" do
    rope = item("Rope")
    stock!(rope, @shop, 100, actor: @owner)
    use(rope, 10, days_ago: 30)
    use(rope, 5, days_ago: 20)
    use(rope, 4, days_ago: 15)
    at(14) { post_stock(@org, @owner, ledger_line(rope, @shop, 3, "return")) } # brought back from a job
    undone = at(12) { post_stock(@org, @owner, ledger_line(rope, @shop, -50, "usage")) }
    at(11) { Inventory::Reversal.call(transaction: undone.stock_transaction, actor: @owner, note: "Wrong item") }
    person = @org.people.create!(name: "Pat")
    out = Checkouts::CheckOut.new(organization: @org, actor: @owner, item: rope, location: @shop, person:, quantity: "6", idempotency_key: "co")
    at(9) { assert out.save }
    at(8) { assert Checkouts::CheckIn.new(checkout: out.checkout, actor: @owner, quantity: "6", idempotency_key: "ci").save }
    refresh!
    assert_equal 16, rate(rope).used, "19 used, 3 brought back; the undone 50 and the returned check-out aren't usage"
    assert_equal 3, rate(rope).uses
  end

  test "a check-out marked lost is usage on the day it went out" do
    drill_bits = item("Drill bits")
    stock!(drill_bits, @shop, 50, actor: @owner)
    use(drill_bits, 2, days_ago: 40)
    use(drill_bits, 2, days_ago: 30)
    person = @org.people.create!(name: "Pat")
    out = Checkouts::CheckOut.new(organization: @org, actor: @owner, item: drill_bits, location: @shop, person:, quantity: "5", idempotency_key: "co")
    assert out.save
    out.checkout.update_columns(checked_out_at: @now - 10.days)
    assert_enqueued_with(job: UsageRatesJob, args: [ @org.id, [ drill_bits.id ] ]) do
      Checkouts::CheckIn.new(checkout: out.checkout, actor: @owner, quantity: "5", outcome: "lost", idempotency_key: "ci").save
    end
    refresh!
    assert_equal [ 9, 3 ], [ rate(drill_bits).used.to_i, rate(drill_bits).uses ]
    assert_in_delta (@now - 10.days).to_f, rate(drill_bits).last_used_at.to_f, 1
  end

  test "the last few weeks count for more than earlier ones" do
    lately, earlier = item("Lately"), item("Earlier")
    [ lately, earlier ].each { |i| stock!(i, @shop, 100, actor: @owner) }
    [ 2, 4, 6 ].each { |d| use(lately, 10, days_ago: d) }
    [ 70, 72, 74 ].each { |d| use(earlier, 10, days_ago: d) }
    refresh!
    assert_equal rate(lately).used, rate(earlier).used
    assert_operator rate(lately).daily_rate, :>, rate(earlier).daily_rate * 4
  end

  test "under 14 days of history or fewer than 3 uses: not enough history yet, never a guess" do
    young = item("Young", days: 10)
    rare = item("Rare")
    [ young, rare ].each { |i| stock!(i, @shop, 100, actor: @owner) }
    [ 1, 3, 5, 7 ].each { |d| use(young, 5, days_ago: d) }
    [ 10, 20 ].each { |d| use(rare, 5, days_ago: d) }
    refresh!
    assert_nil rate(young).daily_rate
    assert_equal 4, rate(young).uses
    assert_nil rate(rare).daily_rate
    assert_not forecast.outlook(young).known?
    assert_nil forecast.outlook(rare).days_left
    assert_nil forecast.suggestion(rare)
  end

  test "older than 90 days doesn't count, and an item no longer used loses its row on the next refresh" do
    use(@gloves, 5, days_ago: 100)
    [ 20, 30, 40 ].each { |d| use(@gloves, 1, days_ago: d) }
    refresh!
    assert_equal 3, rate(@gloves).used
    refresh!(now: @now + 100.days)
    assert_nil rate(@gloves), "nothing in the 90 days before then"
  end

  test "refreshing some items leaves the others alone" do
    tape = item("Tape")
    stock!(tape, @shop, 100, actor: @owner)
    [ 5, 10, 15 ].each { |d| use(@gloves, 1, days_ago: d) && use(tape, 1, days_ago: d) }
    refresh!(item_ids: [ @gloves.id ])
    assert rate(@gloves)
    assert_nil rate(tape)
    refresh!
    assert rate(tape)
  end

  test "a place with its own minimum has its own rate, from use there and in places inside it" do
    truck = create_location(@org, name: "Truck").tap { |l| l.update_columns(created_at: @now - 120.days) }
    bin = create_location(@org, name: "Bin", parent: truck)
    stock!(@gloves, bin, 40, actor: @owner)
    @org.reorder_levels.create!(item: @gloves, location: truck, min_quantity: 5)
    [ 4, 8, 12 ].each { |d| use(@gloves, 2, days_ago: d, location: bin) }
    [ 5, 9, 13 ].each { |d| use(@gloves, 10, days_ago: d) }
    refresh!
    assert_equal 6, rate(@gloves, location: truck).used
    assert_equal 36, rate(@gloves).used
    assert_nil rate(@gloves, location: @shop), "no minimum at the shop: no rate of its own"
    level = @org.reorder_levels.find_by!(location: truck)
    outlook = forecast.place_outlooks(@gloves, [ level ]).fetch(level.id)
    assert outlook.known?
    assert_equal 34, outlook.on_hand, "40 put in the bin, 6 used from it"
  end

  test "days left and the day it runs out, from what's on hand now" do
    (1..20).each { |n| use(@gloves, 6, days_ago: n * 3) }
    refresh!
    outlook = forecast.outlook(@gloves.reload)
    assert_equal 380, outlook.on_hand
    expected = (380 / rate(@gloves).daily_rate).floor
    assert_equal expected, outlook.days_left
    assert_equal forecast.today + expected, outlook.runs_out_on
    assert_equal 0, rate(@gloves).days_left(0)
  end

  test "a use, a write-off, something brought back or undone works the item's rate out again; a delivery doesn't" do
    assert_enqueued_with(job: UsageRatesJob, args: [ @org.id, [ @gloves.id ] ]) { post_stock(@org, @owner, ledger_line(@gloves, @shop, -1, "usage")) }
    assert_enqueued_with(job: UsageRatesJob) { post_stock(@org, @owner, ledger_line(@gloves, @shop, -1, "expired")) }
    assert_enqueued_with(job: UsageRatesJob) { post_stock(@org, @owner, ledger_line(@gloves, @shop, 1, "return")) }
    assert_no_enqueued_jobs(only: UsageRatesJob) { post_stock(@org, @owner, ledger_line(@gloves, @shop, 5, "receipt"), kind: "receipt") }
    assert_no_enqueued_jobs(only: UsageRatesJob) { post_stock(@org, @owner, ledger_line(@gloves, @shop, -1, "correction")) }
  end

  test "the job works out one organization's items, or every organization's each night" do
    [ 5, 10, 15 ].each { |d| use(@gloves, 1, days_ago: d) }
    UsageRatesJob.perform_now(@org.id, [ @gloves.id ])
    assert rate(@gloves)
    UsageRate.where(organization: @org).delete_all
    UsageRatesJob.perform_now
    assert rate(@gloves)
  end

  test "items list: soonest to run out first, out of stock before anything, items without a rate last; and within N days" do
    slow, fast, none, out = item("Slow"), item("Fast"), item("None"), item("Out")
    { slow => 100, fast => 100, none => 5, out => 3 }.each { |i, q| stock!(i, @shop, q, actor: @owner) }
    [ 10, 20, 30 ].each { |d| use(slow, 1, days_ago: d) && use(fast, 10, days_ago: d) && use(out, 1, days_ago: d) } # out's all used
    refresh!
    scope = @org.items.where(id: [ slow, fast, none, out ].map(&:id))
    assert_equal %w[Out Fast Slow None], Inventory::Forecast.order_by_runs_out(scope).map(&:name)
    fast_days = forecast.outlook(fast.reload).days_left
    assert_equal %w[Fast Out], Inventory::Forecast.runs_out_within(scope, fast_days + 1).order(:name).map(&:name)
    assert_equal %w[Out], Inventory::Forecast.runs_out_within(scope, 0).map(&:name)
  end

  test "seasonality: with a year of history, the same weeks last year used clearly more" do
    salt = item("Road salt", days: 400)
    stock!(salt, @shop, 1_000, actor: @owner)
    [ 350, 348, 345, 342, 340 ].each { |d| use(salt, 30, days_ago: d) } # the coming four weeks, a year ago
    [ 10, 20, 30, 40 ].each { |d| use(salt, 5, days_ago: d) }
    refresh!
    found = rate(salt)
    assert_equal [ 150, 5 ], [ found.last_year_used.to_i, found.last_year_uses ]
    assert_operator found.seasonal_ratio, :>=, Inventory::Forecast::SEASON_RATIO
    assert_equal 4, found.uses, "last year's uses aren't in the recent rate"
  end

  test "seasonality: less than a year of history, or last year about the same, says nothing" do
    young = item("Young salt", days: 352) # first record just inside last year's four weeks, not before them
    steady = item("Steady", days: 400)
    [ young, steady ].each { |i| stock!(i, @shop, 1_000, actor: @owner) }
    [ 350, 345, 340 ].each { |d| use(young, 30, days_ago: d) && use(steady, 5, days_ago: d) } # 15 in 4 weeks: about 0.5 a day
    [ 10, 20, 30 ].each { |d| use(young, 5, days_ago: d) }
    (1..9).each { |n| use(steady, 5, days_ago: (n * 10) - 5) } # about 0.5 a day lately too
    refresh!
    assert_nil rate(young).last_year_used, "not a whole year of history"
    assert_nil rate(young).seasonal_ratio
    assert_not_nil rate(steady).last_year_used
    assert_nil rate(steady).seasonal_ratio
  end

  test "seasonality: busy this time last year and hardly used lately" do
    heater = item("Heater fuel", days: 400)
    stock!(heater, @shop, 1_000, actor: @owner)
    [ 350, 345, 340 ].each { |d| use(heater, 20, days_ago: d) }
    use(heater, 1, days_ago: 10)
    refresh!
    assert_equal :none_lately, rate(heater).seasonal_ratio
  end

  test "suggested minimum: daily rate × (lead time + 7 safety days), rounded up, and four weeks' use to reorder" do
    vendor = @org.vendors.create!(name: "Northern Filtration", lead_time_days: 5)
    @gloves.update!(vendor:)
    (1..20).each { |n| use(@gloves, 6, days_ago: n * 3) }
    refresh!
    daily = rate(@gloves).daily_rate
    suggestion = forecast.suggestion(@gloves.reload)
    assert_equal (daily * 12).ceil, suggestion.minimum
    assert_equal (daily * 28).ceil, suggestion.reorder_quantity
    assert_equal :typed, suggestion.lead.source
    assert suggestion.new?
    assert_equal "new", suggestion.kind
  end

  test "suggested reorder amounts come in whole packs, and small amounts keep the unit's decimals" do
    case_item = item("Cable ties")
    case_item.item_packs.create!(organization: @org, name: "Case", quantity: 50, for_ordering: true)
    assert_equal 50, Inventory::Forecast.reorder_for(case_item.reload, BigDecimal("0.3"))
    assert_equal 100, Inventory::Forecast.reorder_for(case_item, BigDecimal("2"))
    kg = @org.units.create!(name: "Kilogram", abbreviation: "kg", decimal_places: 2)
    saffron = item("Saffron", unit: kg)
    assert_equal BigDecimal("0.15"), Inventory::Forecast.minimum_for(saffron, BigDecimal("0.0101"), 7)
    assert_equal 23, Inventory::Forecast.round_up(BigDecimal("22.79"), saffron)
  end

  test "a minimum is suggested again only when it's far off: under half or over twice, and 2 or more away" do
    assert Inventory::Forecast.stale?(4, 10)
    assert Inventory::Forecast.stale?(30, 10)
    assert_not Inventory::Forecast.stale?(6, 10)
    assert_not Inventory::Forecast.stale?(1, 2.5), "only 1.5 off"
    assert_not Inventory::Forecast.stale?(nil, 10)
    (1..20).each { |n| use(@gloves, 6, days_ago: n * 3) }
    refresh!
    @gloves.update!(min_quantity: 30)
    assert_nil forecast.suggestion(@gloves.reload), "30 is about right for 2 a day and the assumed 7 days"
    @gloves.update!(min_quantity: 200)
    assert_equal "high", forecast.suggestion(@gloves.reload).kind
    @gloves.update!(min_quantity: 3)
    assert_equal "low", forecast.suggestion(@gloves.reload).kind
  end

  test "an item with minimums only at its places gets suggestions per place, not one for the item" do
    truck = create_location(@org, name: "Truck").tap { |l| l.update_columns(created_at: @now - 120.days) }
    stock!(@gloves, truck, 40, actor: @owner)
    level = @org.reorder_levels.create!(item: @gloves, location: truck, min_quantity: 50)
    (1..10).each { |n| use(@gloves, 3, days_ago: n * 3, location: truck) }
    refresh!
    assert_nil forecast.suggestion(@gloves.reload)
    place = forecast.place_suggestion(level, rate(@gloves, location: truck))
    assert_equal "high", place.kind
    assert_equal truck, place.location
    assert_equal "#{@gloves.id}-#{truck.id}", place.key
  end

  test "what runs out before more can arrive: an open order's expected date, else an order placed today after the lead time" do
    @org.update!(features: @org.features | [ "purchasing" ])
    vendor = @org.vendors.create!(name: "Acme", lead_time_days: 20)
    tape, oil, plenty = item("Tape", vendor:), item("Oil", vendor:), item("Plenty", vendor:)
    { tape => 40, oil => 40, plenty => 430 }.each { |i, q| stock!(i, @shop, q, actor: @owner) }
    (1..10).each { |n| [ tape, oil, plenty ].each { |i| use(i, 3, days_ago: n * 3) } } # about 1 a day each
    po = @org.purchase_orders.create!(vendor:, ship_to_location: @shop)
    po.lines.create!(organization: @org, item: oil, quantity_ordered: 20, unit_cost: 1)
    Purchasing::Workflow.submit!(po:, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po:, actor: @owner, expected_on: forecast.today + 2)
    refresh!
    shortfalls = forecast.running_out_before_delivery
    assert_equal [ "Tape" ], shortfalls.map { |s| s.item.name }, "oil arrives in 2 days; plenty lasts a year"
    tape_short = shortfalls.first
    assert_equal forecast.today + 20, tape_short.arrives_on
    assert_nil tape_short.order
    assert_operator tape_short.runs_out_on, :<, tape_short.arrives_on
  end
end
