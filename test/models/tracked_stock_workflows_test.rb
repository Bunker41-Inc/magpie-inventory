require "test_helper"

# Lots and serial numbers through receiving and picking, and what counts as
# used on a job (ADR-030).
class TrackedStockWorkflowsTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[checkouts jobs purchasing pick_lists lots serials])
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van")
    @vendor = @org.vendors.create!(name: "Acme Supply")
  end

  # ---- job cost ------------------------------------------------------------------

  test "a tool lent to a job and returned costs the job nothing" do
    drill = create_item(@org, name: "Drill", item_type: "equipment", cost: "300.00", serialized: true)
    unit = drill.item_units.create!(organization: @org, serial_number: "D-1", status: "retired")
    post_stock(@org, @owner, ledger_line(drill, @shop, 1, "initial", item_unit: unit))
    job = @org.jobs.create!(name: "Bridge")
    out = Checkouts::CheckOut.new(organization: @org, actor: @owner, item: drill, location: @shop, item_unit: unit, job:, idempotency_key: "co")
    assert out.save
    assert_empty job.consumption, "lent, not used"
    assert Checkouts::CheckIn.new(checkout: out.checkout, actor: @owner, idempotency_key: "ci").save
    assert_empty job.consumption
    assert_equal 0, job.total_cost
  end

  test "parts used, picked for the job and handed back make up its cost, at what they cost then" do
    pipe = create_item(@org, name: "Pipe", cost: "4.00")
    stock!(pipe, @shop, 20, actor: @owner)
    job = @org.jobs.create!(name: "Remodel")
    post_stock(@org, @owner, ledger_line(pipe, @shop, -5, "usage"), job:)
    post_stock(@org, @owner, ledger_line(pipe, @shop, 1, "return"), job:)
    pipe.update!(cost: "10.00")

    list = @org.pick_lists.create!(name: "For the job", job:)
    line = list.lines.create!(item: pipe, location: @shop, quantity_requested: 3)
    Picking::Workflow.ready!(list:, actor: @owner)
    Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 3, mode: "set")
    Picking::Workflow.complete!(list:, actor: @owner)

    moved = @org.pick_lists.create!(name: "To the van", job:, outcome: "move", destination_location: @van)
    moved_line = moved.lines.create!(item: pipe, location: @shop, quantity_requested: 2)
    Picking::Workflow.ready!(list: moved, actor: @owner)
    Picking::Workflow.pick!(list: moved, actor: @owner, line: moved_line, quantity: 2, mode: "set")
    Picking::Workflow.complete!(list: moved, actor: @owner)

    assert_equal [ 7 ], job.consumption.map { |r| r[:quantity].to_i }, "5 used − 1 back + 3 picked; moving stock isn't using it"
    assert_equal BigDecimal("46"), job.total_cost, "4 × 4.00 at the old cost + 3 × 10.00"
  end

  test "a reversed change no longer counts against the job" do
    pipe = create_item(@org, name: "Pipe", cost: "4.00")
    stock!(pipe, @shop, 10, actor: @owner)
    job = @org.jobs.create!(name: "Remodel")
    used = post_stock(@org, @owner, ledger_line(pipe, @shop, -3, "usage"), job:)
    Inventory::Reversal.call(transaction: used.stock_transaction, actor: @owner, note: "Wrong job")
    assert_empty job.consumption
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

  # ---- picking ---------------------------------------------------------------------

  test "lot-tracked lines are split by lot, first to expire first, when the list is ready" do
    oil = create_item(@org, name: "Oil", track_expiry: true)
    expired = lot!(oil, "OLD", 1.week.ago, 50)
    soon = lot!(oil, "SOON", 2.months.from_now, 10)
    later = lot!(oil, "LATER", 1.year.from_now, 40)
    undated = lot!(oil, "NODATE", nil, 100)

    other = @org.pick_lists.create!(name: "Earlier list")
    other.lines.create!(item: oil, location: @shop, quantity_requested: 4)
    Picking::Workflow.ready!(list: other, actor: @owner)
    assert_equal soon, other.lines.sole.lot

    list = @org.pick_lists.create!(name: "Service kit")
    list.lines.create!(item: oil, location: @shop, quantity_requested: 30)
    Picking::Workflow.ready!(list:, actor: @owner)
    lines = list.lines.reload.to_a
    assert_equal [ [ soon, 6 ], [ later, 24 ] ], lines.map { |l| [ l.lot, l.quantity_requested.to_i ] }, "skips the expired lot and what the other list takes"
    assert_equal 30, Reservation.reserved_quantity(oil, @shop) - 4
    assert_not_includes lines.map(&:lot), expired
    assert_not_includes lines.map(&:lot), undated
  end

  test "picking a lot is limited to what's in it, and the picker can switch lot" do
    oil = create_item(@org, name: "Oil", track_lots: true)
    a = lot!(oil, "A", 1.month.from_now, 5)
    b = lot!(oil, "B", 6.months.from_now, 20)
    list = @org.pick_lists.create!(name: "Kit", outcome: "move", destination_location: @van)
    list.lines.create!(item: oil, location: @shop, quantity_requested: 5)
    Picking::Workflow.ready!(list:, actor: @owner)
    line = list.lines.sole
    assert_equal a, line.lot

    Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 3, mode: "set")
    error = assert_raises(Picking::Error) { Picking::Workflow.choose_lot!(list:, actor: @owner, line:, lot: oil.lots.create!(organization: @org, number: "GONE", expires_on: 1.day.ago)) }
    assert_match(/expired/, error.message)
    Picking::Workflow.choose_lot!(list:, actor: @owner, line:, lot: b)
    Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 5, mode: "set")
    Picking::Workflow.complete!(list:, actor: @owner)
    assert_equal 15, level(oil, @shop, lot: b)
    assert_equal 5, level(oil, @shop, lot: a)
    assert_equal 5, level(oil, @van, lot: b), "the lot moves with the stock"
  end

  test "a lot can't be picked beyond its stock" do
    oil = create_item(@org, name: "Oil", track_lots: true)
    lot!(oil, "A", nil, 4)
    list = @org.pick_lists.create!(name: "Kit")
    list.lines.create!(item: oil, location: @shop, quantity_requested: 10)
    Picking::Workflow.ready!(list:, actor: @owner)
    line = list.lines.sole
    error = assert_raises(Picking::Error) { Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 5, mode: "set") }
    assert_match(/only 4.* left in lot A/, error.message)
  end

  test "with no lot in stock the line waits for the picker to choose one" do
    oil = create_item(@org, name: "Oil", track_lots: true)
    list = @org.pick_lists.create!(name: "Kit")
    line = list.lines.create!(item: oil, location: @shop, quantity_requested: 2)
    Picking::Workflow.ready!(list:, actor: @owner)
    assert_nil line.reload.lot
    error = assert_raises(Picking::Error) { Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 1) }
    assert_match(/Choose which lot/, error.message)
  end

  test "serialized lines are picked by serial number and the units move on completion" do
    radio = create_item(@org, name: "Radio", item_type: "equipment", serialized: true)
    units = %w[R-1 R-2 R-3].map do |serial|
      radio.item_units.create!(organization: @org, serial_number: serial, status: "retired").tap { |u| post_stock(@org, @owner, ledger_line(radio, @shop, 1, "initial", item_unit: u)) }
    end
    elsewhere = radio.item_units.create!(organization: @org, serial_number: "R-9", status: "retired")
    post_stock(@org, @owner, ledger_line(radio, @van, 1, "initial", item_unit: elsewhere))

    list = @org.pick_lists.create!(name: "Crew radios", outcome: "move", destination_location: @van)
    line = list.lines.create!(item: radio, location: @shop, quantity_requested: 2)
    Picking::Workflow.ready!(list:, actor: @owner)

    assert_raises(Picking::Error) { Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 2, mode: "set") }
    assert_raises(Picking::Error) { Picking::Workflow.pick!(list:, actor: @owner, line:) }
    error = assert_raises(Picking::Error) { Picking::Workflow.pick!(list:, actor: @owner, line:, unit: elsewhere) }
    assert_match(/R-9 is at Van, not Shop/, error.message)

    Picking::Workflow.pick!(list:, actor: @owner, line:, unit: units[0])
    assert_raises(Picking::Error) { Picking::Workflow.pick!(list:, actor: @owner, line:, unit: units[0]) }
    Picking::Workflow.pick!(list:, actor: @owner, line:, unit: units[1])
    assert_raises(Picking::Error) { Picking::Workflow.pick!(list:, actor: @owner, line:, unit: units[2]) } # only 2 requested
    Picking::Workflow.pick!(list:, actor: @owner, line:, unit: units[1], mode: "remove")
    Picking::Workflow.pick!(list:, actor: @owner, line:, unit: units[2])
    assert_equal 2, line.reload.quantity_picked

    other = @org.pick_lists.create!(name: "Other")
    other_line = other.lines.create!(item: radio, location: @shop, quantity_requested: 1)
    Picking::Workflow.ready!(list: other, actor: @owner)
    error = assert_raises(Picking::Error) { Picking::Workflow.pick!(list: other, actor: @owner, line: other_line, unit: units[2]) }
    assert_match(/R-3 is already picked on #{list.reference}/, error.message)

    Picking::Workflow.complete!(list:, actor: @owner)
    assert_equal [ @van.id, @van.id, @shop.id ], [ units[0], units[2], units[1] ].map { |u| u.reload.location_id }
    assert units.all? { |u| u.reload.in_stock? }
    assert_equal 1, level(radio, @shop)
    assert Inventory::Verifier.new(@org).run.ok?
  end

  test "picked serial units are used up when the list removes stock" do
    pump = create_item(@org, name: "Pump, rebuilt", serialized: true)
    unit = pump.item_units.create!(organization: @org, serial_number: "P-1", status: "retired")
    post_stock(@org, @owner, ledger_line(pump, @shop, 1, "initial", item_unit: unit))
    job = @org.jobs.create!(name: "Overhaul")
    list = @org.pick_lists.create!(name: "Pump", job:)
    line = list.lines.create!(item: pump, location: @shop, quantity_requested: 1)
    Picking::Workflow.ready!(list:, actor: @owner)
    Picking::Workflow.pick!(list:, actor: @owner, line:, unit:)
    Picking::Workflow.complete!(list:, actor: @owner)
    assert_equal "retired", unit.reload.status
    assert_equal [ 1 ], job.consumption.map { |r| r[:quantity].to_i }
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

  def lot!(item, number, expires_on, quantity)
    lot = item.lots.create!(organization: @org, number:, expires_on: expires_on&.to_date)
    post_stock(@org, @owner, ledger_line(item, @shop, quantity, "initial", lot:))
    lot
  end
end
