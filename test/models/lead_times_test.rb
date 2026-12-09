require "test_helper"

# How long each vendor's orders really take (Purchasing::LeadTimes, ADR-078): from placing an order to its first
# delivery, in the organization's days, the middle of the last 10 once 3 have arrived. What someone typed always wins.
class LeadTimesTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @now = Time.current
    @shop = create_location(@org, name: "Shop")
    @vendor = @org.vendors.create!(name: "Northern Filtration")
  end

  # An order placed `placed` and first received `received` (and again later, which doesn't count).
  def delivered(placed, received, vendor: @vendor)
    po = @org.purchase_orders.create!(vendor:, ship_to_location: @shop)
    po.update_columns(status: "received", ordered_at: placed)
    po.receipts.create!(organization: @org, location: @shop, idempotency_key: SecureRandom.uuid, received_at: received)
    po.receipts.create!(organization: @org, location: @shop, idempotency_key: SecureRandom.uuid, received_at: received + 9.days)
    po
  end

  def lead_times = Purchasing::LeadTimes.new(@org)

  test "the middle of the last orders that arrived, once there are 3 of them" do
    [ 4, 6, 9 ].each_with_index { |days, n| delivered(@now - (30 + n).days, @now - (30 + n - days).days) }
    learned = lead_times.for(@vendor)
    assert_equal [ 6, 3 ], [ learned.days, learned.orders ]
    other = @org.vendors.create!(name: "Two orders only")
    2.times { |n| delivered(@now - (20 + n).days, @now - (15 + n).days, vendor: other) }
    assert_nil lead_times.for(other)
  end

  test "only the last 10 orders count, and orders never placed or never received don't" do
    10.times { |n| delivered(@now - (10 + n).days, @now - (10 + n - 3).days) }
    2.times { |n| delivered(@now - (200 + n).days, @now - (200 + n - 40).days) } # long ago, and slow
    @org.purchase_orders.create!(vendor: @vendor, ship_to_location: @shop).update_columns(status: "ordered", ordered_at: @now - 50.days)
    learned = lead_times.for(@vendor)
    assert_equal [ 3, 10 ], [ learned.days, learned.orders ]
  end

  test "days are the organization's: ordered late one evening and here the next morning is a day" do
    @org.update!(time_zone: "Pacific Time (US & Canada)")
    evening = @org.zone.local(2026, 11, 2, 23, 30)
    3.times { |n| delivered(evening - n.weeks, evening - n.weeks + 8.5.hours) } # next morning, the same day in UTC
    assert_equal 1, lead_times.for(@vendor).days
  end

  test "what's typed wins; learned stands in when nothing is typed, for expected dates too, and says so" do
    [ 5, 6, 6 ].each_with_index { |days, n| delivered(@now - (30 + n).days, @now - (30 + n - days).days) }
    today = @org.zone.today
    lead = lead_times.lead_for(@vendor)
    assert_equal [ 6, :learned, 3 ], [ lead.days, lead.source, lead.orders ]
    assert_equal 6, @vendor.planning_lead_time_days
    assert_equal today + 6, @vendor.expected_on(today)
    assert_nil @vendor.lead_time_days, "never written by itself"

    @vendor.update!(lead_time_days: 4)
    lead = Purchasing::LeadTimes.new(@org).lead_for(@vendor.reload)
    assert_equal [ 4, :typed ], [ lead.days, lead.source ]
    assert_equal today + 4, @vendor.expected_on(today)
    assert_equal [ 7, :assumed ], lead_times.lead_for(nil).then { |l| [ l.days, l.source ] }
    assert_equal :assumed, lead_times.lead_for(@org.vendors.create!(name: "New")).source
  end

  test "placing an order with a vendor that has no lead time set expects it after the learned one" do
    [ 5, 6, 6 ].each_with_index { |days, n| delivered(@now - (30 + n).days, @now - (30 + n - days).days) }
    item = create_item(@org, name: "Filter", vendor: @vendor)
    po = @org.purchase_orders.create!(vendor: @vendor, ship_to_location: @shop)
    po.lines.create!(organization: @org, item:, quantity_ordered: 2, unit_cost: 1)
    Purchasing::Workflow.submit!(po:, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po:, actor: @owner)
    assert_equal @org.zone.today + 6, po.reload.expected_on
  end
end
