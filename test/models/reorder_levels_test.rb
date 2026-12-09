require "test_helper"

# Minimum by location (ADR-025): on hand includes sublocations, alerts go to
# people who can see the location, reorder suggestions ship there, and the
# low-stock report lists each location below its minimum.
class ReorderLevelsTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[purchasing])
    @warehouse = create_location(@org, name: "Warehouse")
    @shelf = create_location(@org, name: "Shelf 2", parent: @warehouse)
    @van = create_location(@org, name: "Van 3", kind: "vehicle")
    @gloves = create_item(@org, name: "Gloves")
  end

  def minimum(item, location, min, reorder = nil) = @org.reorder_levels.create!(item:, location:, min_quantity: min, reorder_quantity: reorder)

  test "on hand includes stock in places inside the location, in one query or one at a time" do
    stock!(@gloves, @shelf, 4, actor: @owner)
    stock!(@gloves, @van, 9, actor: @owner)
    level = minimum(@gloves, @warehouse, 5)
    assert_equal 4, level.reload.on_hand
    assert_equal 4, @org.reorder_levels.with_on_hand.find(level.id).on_hand
    assert level.low?
    assert_equal :low, level.stock_state
    assert_equal [ level.id ], @org.reorder_levels.below_minimum.pluck(:id)
  end

  test "one minimum per item and location, in the same organization, never negative" do
    minimum(@gloves, @van, 2)
    duplicate = @org.reorder_levels.build(item: @gloves, location: @van, min_quantity: 3)
    assert_not duplicate.valid?
    assert_includes duplicate.errors.full_messages.join, "already has a minimum"
    assert_not @org.reorder_levels.build(item: @gloves, location: @shelf, min_quantity: -1).valid?
    assert_not @org.reorder_levels.build(item: @gloves, location: @shelf, min_quantity: 1, reorder_quantity: 0).valid?

    other_org, = setup_org
    foreign = create_location(other_org, name: "Elsewhere")
    level = @org.reorder_levels.build(item: @gloves, location: foreign, min_quantity: 1)
    assert_not level.valid?
    assert_includes level.errors.full_messages.join, "same organization"
  end

  test "a location minimum opens one alert, notifies only people who can see that location, and resolves" do
    stock!(@gloves, @van, 6, actor: @owner)
    stock!(@gloves, @shelf, 50, actor: @owner)
    minimum(@gloves, @van, 3)
    van_manager = add_member(@org, nil, "manager", locations: [ @van ])
    shelf_manager = add_member(@org, nil, "manager", locations: [ @warehouse ])

    post_stock(@org, @owner, ledger_line(@gloves, @van, -4, "usage"))
    2.times { Alerts::Evaluator.check_stock(@org, [ @gloves.id ]) }
    alert = @org.alerts.open.sole
    assert_equal "low_stock", alert.kind
    assert_equal "Gloves is low at Van 3", alert.title
    assert_equal @van.id, alert.data["location_id"]
    2.times { Alerts::Summary.deliver(@org, force: true) }
    assert Notification.exists?(user: @user, kind: "low_stock")
    assert Notification.exists?(user: van_manager.user, kind: "low_stock")
    assert_not Notification.exists?(user: shelf_manager.user), "can't see the van"
    assert_equal 1, Notification.where(user: @user, kind: "low_stock").count, "notified once"

    post_stock(@org, @owner, ledger_line(@gloves, @van, -2, "usage"))
    Alerts::Evaluator.check_stock(@org, [ @gloves.id ])
    assert_equal [ "out_of_stock" ], @org.alerts.open.pluck(:kind)
    assert_equal "Gloves is out at Van 3", @org.alerts.open.sole.title

    post_stock(@org, @owner, ledger_line(@gloves, @van, 10, "receipt"))
    Alerts::Evaluator.check_stock(@org, [ @gloves.id ])
    assert_empty @org.alerts.open, "the organization-wide stock (60) was never low: no minimum on the item"
  end

  test "removing a minimum or archiving its location closes its alert; saving one checks straight away" do
    level = nil
    assert_enqueued_with(job: StockAlertsJob, args: [ @org.id, [ @gloves.id ] ]) { level = minimum(@gloves, @van, 3) }
    Alerts::Evaluator.check_stock(@org, [ @gloves.id ])
    assert_equal [ "out_of_stock" ], @org.alerts.open.pluck(:kind)
    level.destroy!
    assert_empty @org.alerts.open

    minimum(@gloves, @van, 3)
    Alerts::Evaluator.check_stock(@org, [ @gloves.id ])
    assert_enqueued_with(job: StockAlertsJob, args: [ @org.id, [ @gloves.id ] ]) { @van.update!(archived_at: Time.current) }
    Alerts::Evaluator.check_stock(@org, [ @gloves.id ])
    assert_empty @org.alerts.open
  end

  test "the low-stock webhook says which location" do
    endpoint = @org.webhook_endpoints.create!(url: "https://93.184.216.34/hook", events: [ "item.low_stock" ])
    stock!(@gloves, @van, 2, actor: @owner)
    minimum(@gloves, @van, 3)
    Alerts::Evaluator.check_stock(@org, [ @gloves.id ])
    payload = endpoint.deliveries.sole.payload
    assert_equal @van.id, payload.dig("data", "location_id")
    assert_equal "Van 3", payload.dig("data", "location")
  end

  test "reorder suggestions: each location ships to itself, net of what's on order there, and the organization-wide line counts them" do
    vendor = @org.vendors.create!(name: "Safety Supply")
    @gloves.update!(vendor:, min_quantity: 30)
    stock!(@gloves, @van, 1, actor: @owner)
    stock!(@gloves, @shelf, 14, actor: @owner)
    minimum(@gloves, @van, 5, 10)
    minimum(@gloves, @warehouse, 12)

    suggestions = Purchasing::ReorderSuggestions.new(@org).call
    assert_equal [ [ "Van 3", 10 ] ], suggestions.select(&:location).map { |s| [ s.location.name, s.suggested ] }, "the warehouse (14 ≥ 12) isn't short"
    org_line = suggestions.find { |s| s.location.nil? }
    assert_equal 0, org_line.on_order, "nothing is on an order yet"
    assert_equal 10, org_line.planned, "the van's planned 10 counts as incoming"
    assert_equal 5, org_line.suggested, "30 − (15 on hand + 10 planned for the van)"

    pos = Purchasing::ReorderSuggestions.new(@org).create_drafts!(actor: @owner, keys: suggestions.map(&:key))
    van_po = pos.find { |po| po.ship_to_location == @van }
    assert_equal [ 10 ], van_po.lines.map(&:quantity_ordered)
    assert_equal @warehouse, pos.find { |po| po != van_po }.ship_to_location, "the rest ship to the main place (the first top-level one), not the first shelf by name"

    remaining = Purchasing::ReorderSuggestions.new(@org).call
    assert_empty remaining.select(&:location), "10 on order for the van covers it"
  end

  test "the low-stock report lists each location below its minimum, and can be limited to one place" do
    stock!(@gloves, @van, 1, actor: @owner)
    stock!(@gloves, @shelf, 1, actor: @owner)
    @gloves.update!(min_quantity: 5)
    minimum(@gloves, @van, 3)
    minimum(@gloves, @shelf, 1)
    report = Reports::LowStock.new(organization: @org, membership: @owner)
    rows = report.rows.map { |r| [ r[:location], r[:quantity].to_i, r[:min].to_i ] }
    assert_equal [ [ "All locations", 2, 5 ], [ "Van 3", 1, 3 ], [ "Warehouse › Shelf 2", 1, 1 ] ], rows
    assert_equal 3, report.count

    van_only = Reports::LowStock.new(organization: @org, membership: @owner, filters: { location_id: @van.id })
    assert_equal [ "Van 3" ], van_only.rows.map { |r| r[:location] }

    restricted = add_member(@org, nil, "manager", locations: [ @warehouse ])
    seen = Reports::LowStock.new(organization: @org, membership: restricted).rows.map { |r| r[:location] }
    assert_not_includes seen, "Van 3"
  end
end
