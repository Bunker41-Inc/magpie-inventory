require "test_helper"

# Lots and serial numbers through receiving (ADR-030).
class TrackedStockWorkflowsTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[checkouts purchasing lots serials])
    @shop = create_location(@org, name: "Shop")
    @vendor = @org.vendors.create!(name: "Acme Supply")
  end

  # ---- receiving -------------------------------------------------------------------

  test "serialized items are received with a serial number for each unit" do
    turbo = create_item(@org, name: "Turbocharger, rebuilt", serialized: true)
    core = turbo.item_units.create!(organization: @org, serial_number: "RM-OLD", status: "retired") # a core coming back rebuilt
    po, line = ordered(turbo, 3, unit_cost: "1800")

    error = assert_raises(Purchasing::Error) { receive(po, line, 3, serials: { line.id => "RM-1\nRM-2" }) }
    assert_match(/enter 3 serial numbers, one for each unit \(2 entered\)/, error.message)
    error = assert_raises(Purchasing::Error) { receive(po, line, 2, serials: { line.id => "RM-1\nrm-1" }) }
    assert_match(/RM-1 is entered twice/, error.message)

    result = receive(po, line, 3, serials: { line.id => "RM-1, RM-2\nrm-old" })
    assert_equal 3, level(turbo, @shop)
    units = turbo.item_units.where(serial_number: %w[RM-1 RM-2 RM-OLD]).order(:serial_number)
    assert units.all? { |u| u.in_stock? && u.location == @shop }
    assert_equal Date.current, units.first.acquired_on
    assert_equal core.id, units.last.id, "the existing serial came back in"
    assert_equal units.map(&:id).sort, result.receipt.lines.sole.item_unit_ids.sort
    assert_equal 3, result.receipt.stock_transaction.stock_movements.where.not(item_unit_id: nil).count
    assert po.reload.received?
    assert Inventory::Verifier.new(@org).run.ok?

    again = receive(po, line, 3, serials: { line.id => "RM-1, RM-2\nRM-OLD" })
    assert again.replayed, "a retry returns the same receipt"
  end

  test "a serial number already in stock can't be received again" do
    turbo = create_item(@org, name: "Turbo", serialized: true)
    unit = turbo.item_units.create!(organization: @org, serial_number: "RM-1", status: "retired")
    post_stock(@org, @owner, ledger_line(turbo, @shop, 1, "initial", item_unit: unit))
    po, line = ordered(turbo, 1)
    error = assert_raises(Purchasing::Error) { receive(po, line, 1, serials: { line.id => "RM-1" }) }
    assert_match(/RM-1 is already in stock/, error.message)
    assert_equal 1, level(turbo, @shop)
  end

  test "lots arrive with their expiry date" do
    oil = create_item(@org, name: "Hydraulic oil", track_expiry: true)
    po, line = ordered(oil, 2, units_per_package: 20)
    receive(po, line, 1, key: "r1", lots: { line.id => "L-77" }, lot_expiries: { line.id => "2027-05-31" })
    lot = oil.lots.find_by!(number: "L-77")
    assert_equal Date.new(2027, 5, 31), lot.expires_on
    assert_equal 20, level(oil, @shop, lot:)

    error = assert_raises(Purchasing::Error) { receive(po, line, 1, key: "r2", lots: { line.id => "l-77" }, lot_expiries: { line.id => "2027-06-30" }) }
    assert_match(/lot L-77 already expires/, error.message)
    error = assert_raises(Purchasing::Error) { receive(po, line, 1, key: "r3", lots: { line.id => "L-78" }, lot_expiries: { line.id => "31/06/2027" }) }
    assert_match(/enter the expiry date as a date/, error.message)

    receive(po, line, 1, key: "r4", lots: { line.id => "l-77" })
    assert_equal 40, level(oil, @shop, lot:), "the same lot, matched whatever the case"
  end

  test "a lot received without an expiry date gets one when it's given later" do
    oil = create_item(@org, name: "Grease", track_expiry: true)
    po, line = ordered(oil, 2)
    receive(po, line, 1, key: "r1", lots: { line.id => "G-1" })
    assert_nil oil.lots.find_by!(number: "G-1").expires_on
    receive(po, line, 1, key: "r2", lots: { line.id => "G-1" }, lot_expiries: { line.id => "2028-01-15" })
    assert_equal Date.new(2028, 1, 15), oil.lots.find_by!(number: "G-1").expires_on
  end

  private

  def ordered(item, packages, unit_cost: "10", units_per_package: 1)
    po = @org.purchase_orders.create!(vendor: @vendor, ship_to_location: @shop)
    line = po.lines.create!(organization: @org, item:, quantity_ordered: packages, unit_cost:, units_per_package:)
    Purchasing::Workflow.submit!(po:, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po:, actor: @owner)
    [ po, line ]
  end

  def receive(po, line, packages, key: "receive", **)
    Purchasing::Receive.call(po:, actor: @owner, location: @shop, quantities: { line.id => packages.to_s }, idempotency_key: key, **)
  end
end
