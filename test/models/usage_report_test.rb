require "test_helper"

# Stock usage and inactive inventory: what counts as usage, the period, and stock on
# hand that wasn't used (the Inactive view's dead stock, ADR-069).
class UsageReportTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van")
    @gloves = create_item(@org, name: "Gloves", cost: "2")
    @tape = create_item(@org, name: "Tape", cost: "5")
    @old = create_item(@org, name: "Old stock", cost: "10")
    stock!(@gloves, @shop, 50, actor: @owner)
    stock!(@gloves, @van, 5, actor: @owner)
    stock!(@tape, @van, 10, actor: @owner)
    stock!(@old, @shop, 7, actor: @owner)
  end

  # The ledger is append-only and stamps movements with the database clock, so
  # backdating means posting while Inventory::Clock says it's earlier. "pick" is
  # stock a pick list took off before they were removed (ADR-071).
  def move(item, location, quantity, reason, days_ago: 0)
    post = -> { reason == "pick" ? old_pick!(@org, @user, item, location, -quantity) : post_stock(@org, @owner, ledger_line(item, location, quantity, reason)) }
    return post.call if days_ago.zero?
    original = Inventory::Clock.method(:now)
    Inventory::Clock.define_singleton_method(:now) { days_ago.days.ago }
    post.call
  ensure
    Inventory::Clock.define_singleton_method(:now, original) if original
  end

  def report(**filters) = Reports::Usage.build(organization: @org, membership: @owner, filters:)

  test "usage is stock used or sold, and picked before pick lists went, per item and place, over the last 30 days by default" do
    move(@gloves, @shop, -5, "usage")
    move(@gloves, @shop, -3, "pick")
    move(@gloves, @van, -1, "usage")
    move(@gloves, @shop, -4, "usage", days_ago: 40)
    move(@tape, @van, -2, "damage")
    post_stock(@org, @owner, [ ledger_line(@tape, @van, -1, "transfer_out"), ledger_line(@tape, @shop, 1, "transfer_in") ], kind: "transfer")

    rows = report.rows.map { |r| r.values_at(:item, :location, :uses, :used, :on_hand) }
    assert_equal [ [ "Gloves", "Shop", 2, 8, 38 ], [ "Gloves", "Van", 1, 1, 4 ] ], rows, "damage and moves aren't usage; 40 days ago is outside the period (but left the shelf)"
    assert_equal 2, report.count

    with_dates = report(date_from: 45.days.ago.to_date.to_s)
    assert_equal 3, with_dates.rows.first[:uses]
    assert_equal [ "Gloves" ], report(location_id: @van.id).rows.map { |r| r[:item] }
  end

  test "inactive: fixing the record (a count's adjustment, a correction) isn't moving stock" do
    counted, used = create_item(@org, name: "Counted widget", cost: "3"), create_item(@org, name: "Used widget", cost: "3")
    [ counted, used ].each { |item| move(item, @shop, 10, "initial", days_ago: 100) }
    post_stock(@org, @owner, ledger_line(counted, @shop, -1, "count_adjustment"), kind: "count")
    move(counted, @shop, -1, "correction")
    move(used, @shop, -1, "usage")
    inactive = report(view: "inactive").rows.map { |r| r[:item] }
    assert_includes inactive, "Counted widget"
    assert_not_includes inactive, "Used widget"
  end

  test "a row per job reference, and the filter finds part of one whatever the case (ADR-064)" do
    post_stock(@org, @owner, ledger_line(@gloves, @shop, -2, "usage"), job_reference: "RO 4512")
    post_stock(@org, @owner, ledger_line(@gloves, @shop, -3, "usage"), job_reference: "RO 4512")
    post_stock(@org, @owner, ledger_line(@gloves, @shop, -1, "usage"), job_reference: "WO-1180")
    move(@gloves, @shop, -4, "usage")

    rows = report.rows.map { |r| r.values_at(:job_reference, :uses, :used) }
    assert_equal [ [ "RO 4512", 2, 5 ], [ nil, 1, 4 ], [ "WO-1180", 1, 1 ] ], rows
    assert_equal 3, report.count
    assert_equal [ [ "Gloves", "RO 4512", 5 ] ], report(job_reference: " ro 45 ").rows.map { |r| r.values_at(:item, :job_reference, :used) }
    assert_includes report.columns.map(&:label), "Job reference"
    assert_not_includes report(view: "inactive", kind: "unused").columns.map(&:label), "Job reference", "inactive stock isn't about jobs"
  end

  test "dead stock: on hand and not used in the period, most valuable first, with when it was last used" do
    move(@gloves, @shop, -5, "usage")
    move(@old, @shop, -1, "usage", days_ago: 100)
    @org.items.create!(name: "Archived").tap { |i| stock!(i, @shop, 3, actor: @owner) }.update!(archived_at: Time.current)

    unused = report(view: "inactive", kind: "unused", days: "30")
    rows = unused.rows.map { |r| r.values_at(:item, :location, :on_hand, :value) }
    assert_equal [ [ "Old stock", "Shop", 6, 60 ], [ "Tape", "Van", 10, 50 ], [ "Gloves", "Van", 5, 10 ] ], rows
    assert_in_delta 100.days.ago, unused.rows.first[:last_used], 5
    assert_nil unused.rows.second[:last_used]
    assert_equal({ "Value of inactive stock" => [ 120, :money ] }, unused.summary)

    viewer = add_member(@org, nil, "viewer", locations: [ @shop ])
    restricted = Reports::Usage.build(organization: @org, membership: viewer, filters: { view: "inactive", kind: "unused" })
    assert_equal [ "Old stock" ], restricted.rows.map { |r| r[:item] }
    assert_nil restricted.summary, "no cost permission, no value"
  end
end
