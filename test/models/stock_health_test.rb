require "test_helper"

# Dashboard stock health (Items::Health) and count freshness (Counts::Freshness).
class StockHealthTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van")
  end

  def item_with(name, quantity, location: @shop, **attrs)
    create_item(@org, name:, **attrs).tap { |item| stock!(item, location, quantity, actor: @owner) if quantity.positive? }
  end

  def counted(item, location, days_ago)
    StockLevel.where(item:, location:).update_all(last_counted_at: days_ago && days_ago.days.ago)
  end

  test "every item lands in one stock health group; location minimums count, for locations you can see" do
    item_with("Healthy", 10, min_quantity: 5)
    item_with("Low", 3, min_quantity: 5)
    low_here = item_with("Low in the van", 2, location: @van)
    @org.reorder_levels.create!(item: low_here, location: @van, min_quantity: 5)
    item_with("Out", 0, min_quantity: 1)
    item_with("No minimum", 4)
    item_with("Archived", 1).update!(archived_at: Time.current)

    health = Items::Health.new(@org, membership: @owner)
    assert_equal({ "healthy" => 1, "low" => 2, "out" => 1, "on_order" => 0, "not_stocked" => 0, "no_min" => 1 }, health.counts)
    assert_equal 60, health.at_risk_percent, "3 of 5 are low or out"
    assert_equal [ "Low", "Low in the van" ], health.scope("low").order(:name).pluck(:name)

    shop_only = add_member(@org, nil, "member", locations: [ @shop ])
    assert_includes Items::Health.new(@org, membership: shop_only).scope("no_min").pluck(:name), "Low in the van", "the van's minimum isn't one they can see"
  end

  test "count freshness: each item as fresh as its least recently counted place, never if any place wasn't counted" do
    [ [ "Week", 2 ], [ "Month", 20 ], [ "Quarter", 60 ], [ "Stale", 200 ], [ "Never", nil ] ].each { |name, days| counted(item_with(name, 1), @shop, days) }
    split = item_with("Split", 1)
    stock!(split, @van, 1, actor: @owner)
    counted(split, @shop, 2)
    counted(split, @van, nil)
    item_with("Gone", 1).tap { |i| counted(i, @shop, 2) }.update!(archived_at: Time.current)

    freshness = Counts::Freshness.new(@org, membership: @owner)
    assert_equal({ "7" => 1, "30" => 1, "90" => 1, "stale" => 1, "never" => 2 }, freshness.counts)
    assert_equal 3, freshness.not_counted_lately
    assert_includes 70..71, freshness.average_days, "(2 + 20 + 60 + 200) / 4"
    assert_equal %w[Never Split], @org.items.where(id: freshness.item_ids("never")).order(:name).pluck(:name)
    assert_raises(ArgumentError) { freshness.item_ids("bogus") }

    shop_only = add_member(@org, nil, "member", locations: [ @shop ])
    restricted = Counts::Freshness.new(@org, membership: shop_only)
    assert_equal 2, restricted.counts["7"], "Split's van stock isn't theirs, so it's fresh for them"
  end
end
