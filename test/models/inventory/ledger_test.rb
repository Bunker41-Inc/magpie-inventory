require "test_helper"

class Inventory::LedgerTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @warehouse = create_location(@org, name: "Warehouse", kind: "warehouse")
    @van = create_location(@org, name: "Van", kind: "vehicle")
    @item = create_item(@org, name: "Drill bits", cost: "2.50")
  end

  test "posting stock writes a transaction, a movement and updates balances" do
    result = post_stock(@org, @owner, ledger_line(@item, @warehouse, 25), note: "Opening stock")

    assert_not result.replayed?
    txn = result.stock_transaction
    assert_equal "adjustment", txn.kind
    assert_equal @user, txn.user
    assert_equal "Opening stock", txn.note
    movement = txn.stock_movements.sole
    assert_equal 25, movement.quantity_delta
    assert_equal 25, movement.quantity_after
    assert_equal BigDecimal("2.5"), movement.unit_cost
    assert_equal 25, level(@item, @warehouse)
    assert_equal 25, @item.reload.quantity_on_hand
  end

  test "removing more than available is rejected and writes nothing" do
    stock!(@item, @warehouse, 3)

    error = assert_raises(Inventory::Ledger::InsufficientStock) do
      post_stock(@org, @owner, ledger_line(@item, @warehouse, -5, "usage"))
    end
    assert_equal 3, error.available
    assert_equal 1, StockTransaction.where(organization: @org).count
    assert_equal 3, level(@item, @warehouse)
  end

  test "organizations may opt in to negative stock" do
    @org.update!(allow_negative_stock: true)
    post_stock(@org, @owner, ledger_line(@item, @warehouse, -2, "usage"))
    assert_equal(-2, level(@item, @warehouse))
  end

  test "retrying with the same idempotency key replays the original result" do
    first = post_stock(@org, @owner, ledger_line(@item, @warehouse, 10), key: "form-123")
    second = post_stock(@org, @owner, ledger_line(@item, @warehouse, 10), key: "form-123")

    assert second.replayed?
    assert_equal first.stock_transaction.id, second.stock_transaction.id
    assert_equal 10, level(@item, @warehouse)
    assert_equal 1, StockMovement.where(organization: @org).count
  end

  test "reusing an idempotency key with different details is a conflict" do
    post_stock(@org, @owner, ledger_line(@item, @warehouse, 10), key: "form-123")
    assert_raises(Inventory::Ledger::IdempotencyConflict) do
      post_stock(@org, @owner, ledger_line(@item, @warehouse, 11), key: "form-123")
    end
    assert_equal 10, level(@item, @warehouse)
  end

  test "idempotency keys are scoped per organization" do
    other_org, _, other_owner = setup_org
    other_item = create_item(other_org)
    other_loc = create_location(other_org)
    post_stock(@org, @owner, ledger_line(@item, @warehouse, 1), key: "shared-key")
    result = post_stock(other_org, other_owner, ledger_line(other_item, other_loc, 1), key: "shared-key")
    assert_not result.replayed?
  end

  test "set mode computes the delta from the locked balance" do
    stock!(@item, @warehouse, 7)
    result = post_stock(@org, @owner, ledger_line(@item, @warehouse, 4, "correction", mode: :set))
    assert_equal(-3, result.movements.sole.quantity_delta)
    assert_equal 4, level(@item, @warehouse)
  end

  test "set mode with no change is a no-op that records nothing" do
    stock!(@item, @warehouse, 7)
    result = post_stock(@org, @owner, ledger_line(@item, @warehouse, 7, "correction", mode: :set))
    assert result.noop?
    assert_equal 1, StockTransaction.where(organization: @org).count
  end

  test "a stale expected quantity is rejected instead of overwriting a concurrent change" do
    stock!(@item, @warehouse, 7)
    error = assert_raises(Inventory::Ledger::StaleQuantity) do
      post_stock(@org, @owner, ledger_line(@item, @warehouse, 4, "correction", mode: :set, expected_quantity: 5))
    end
    assert_equal 7, error.current
    assert_equal 7, level(@item, @warehouse)
  end

  test "transfers move stock atomically between locations" do
    stock!(@item, @warehouse, 25)
    stock!(@item, @van, 10)

    post_stock(@org, @owner, [
      ledger_line(@item, @warehouse, -5, "transfer_out"),
      ledger_line(@item, @van, 5, "transfer_in")
    ], kind: "transfer")

    assert_equal 20, level(@item, @warehouse)
    assert_equal 15, level(@item, @van)
    assert_equal 35, @item.reload.quantity_on_hand
  end

  test "a failing line rolls back the whole transaction" do
    stock!(@item, @warehouse, 2)
    assert_raises(Inventory::Ledger::InsufficientStock) do
      post_stock(@org, @owner, [
        ledger_line(@item, @van, 5, "transfer_in"),
        ledger_line(@item, @warehouse, -5, "transfer_out")
      ], kind: "transfer")
    end
    assert_equal 2, level(@item, @warehouse)
    assert_equal 0, level(@item, @van)
  end

  test "items and locations from another organization are rejected" do
    other_org, = setup_org
    foreign_item = create_item(other_org)
    foreign_location = create_location(other_org)

    assert_raises(Inventory::Ledger::InvalidLine) { post_stock(@org, @owner, ledger_line(foreign_item, @warehouse, 1)) }
    assert_raises(Inventory::Ledger::InvalidLine) { post_stock(@org, @owner, ledger_line(@item, foreign_location, 1)) }
    assert_equal 0, StockMovement.count
  end

  test "an actor from another organization cannot post" do
    _other_org, _, foreign_owner = setup_org
    assert_raises(Authorization::NotAuthorized) { post_stock(@org, foreign_owner, ledger_line(@item, @warehouse, 1)) }
  end

  test "viewers cannot change stock" do
    viewer = add_member(@org, nil, "viewer")
    assert_raises(Authorization::NotAuthorized) { post_stock(@org, viewer, ledger_line(@item, @warehouse, 1)) }
  end

  test "suspended members cannot change stock" do
    member = add_member(@org, nil, "member")
    member.update!(status: "suspended")
    assert_raises(Authorization::NotAuthorized) { post_stock(@org, member, ledger_line(@item, @warehouse, 1)) }
  end

  test "location-restricted members can only change stock inside their locations" do
    shelf = create_location(@org, name: "Shelf A", parent: @van)
    member = add_member(@org, nil, "member", locations: [ @van ])

    post_stock(@org, member, ledger_line(@item, shelf, 1))
    assert_raises(Authorization::NotAuthorized) { post_stock(@org, member, ledger_line(@item, @warehouse, 1)) }
  end

  test "quantities respect the unit's decimal places" do
    assert_raises(Inventory::Ledger::InvalidLine) { post_stock(@org, @owner, ledger_line(@item, @warehouse, "1.5")) }

    kg = @org.units.create!(name: "Kilogram", abbreviation: "kg", decimal_places: 3)
    flour = create_item(@org, name: "Flour", unit: kg)
    post_stock(@org, @owner, ledger_line(flour, @warehouse, "1.255"))
    assert_equal BigDecimal("1.255"), level(flour, @warehouse)
    assert_raises(Inventory::Ledger::InvalidLine) { post_stock(@org, @owner, ledger_line(flour, @warehouse, "0.0001")) }
  end

  test "floats are refused" do
    assert_raises(Inventory::Ledger::InvalidLine) { post_stock(@org, @owner, ledger_line(@item, @warehouse, 1.0)) }
  end

  test "lot-tracked items require a lot and keep per-lot balances" do
    milk = create_item(@org, name: "Milk", track_expiry: true)
    assert_raises(Inventory::Ledger::InvalidLine) { post_stock(@org, @owner, ledger_line(milk, @warehouse, 5)) }

    lot_a = milk.lots.create!(organization: @org, number: "A1", expires_on: 1.week.from_now)
    lot_b = milk.lots.create!(organization: @org, number: "B1", expires_on: 2.weeks.from_now)
    post_stock(@org, @owner, [ ledger_line(milk, @warehouse, 5, lot: lot_a), ledger_line(milk, @warehouse, 3, lot: lot_b) ])

    assert_equal 5, level(milk, @warehouse, lot: lot_a)
    assert_equal 3, level(milk, @warehouse, lot: lot_b)
    assert_equal 8, milk.reload.quantity_on_hand
  end

  test "serialized units track status and location through movements" do
    saw = create_item(@org, name: "Table saw", item_type: "equipment", serialized: true)
    unit = saw.item_units.create!(organization: @org, serial_number: "TS-001", status: "retired")

    post_stock(@org, @owner, ledger_line(saw, @warehouse, 1, item_unit: unit))
    assert_equal [ "in_stock", @warehouse.id ], [ unit.reload.status, unit.location_id ]

    post_stock(@org, @owner, [
      ledger_line(saw, @warehouse, -1, "transfer_out", item_unit: unit),
      ledger_line(saw, @van, 1, "transfer_in", item_unit: unit)
    ], kind: "transfer")
    assert_equal @van.id, unit.reload.location_id

    assert_raises(Inventory::Ledger::InvalidLine) do
      post_stock(@org, @owner, ledger_line(saw, @warehouse, -1, "usage", item_unit: unit))
    end

    post_stock(@org, @owner, ledger_line(saw, @van, -1, "checkout", item_unit: unit), kind: "checkout")
    assert_equal [ "checked_out", nil ], [ unit.reload.status, unit.location_id ]
    assert_equal 0, saw.reload.quantity_on_hand
  end

  test "serialized units cannot be moved out without being moved in" do
    saw = create_item(@org, name: "Saw", serialized: true, item_type: "equipment")
    unit = saw.item_units.create!(organization: @org, serial_number: "S1", status: "retired")
    post_stock(@org, @owner, ledger_line(saw, @warehouse, 1, item_unit: unit))

    assert_raises(Inventory::Ledger::InvalidLine) do
      post_stock(@org, @owner, ledger_line(saw, @warehouse, -1, "transfer_out", item_unit: unit), kind: "transfer")
    end
    assert_equal "in_stock", unit.reload.status
  end

  test "archived items accept only cleanup movements" do
    stock!(@item, @warehouse, 4)
    @item.archive!
    assert_raises(Inventory::Ledger::InvalidLine) { post_stock(@org, @owner, ledger_line(@item.reload, @warehouse, 1)) }
    post_stock(@org, @owner, ledger_line(@item, @warehouse, 0, "correction", mode: :set))
    assert_equal 0, level(@item, @warehouse)
  end

  test "ledger rows are append-only at the database level" do
    result = post_stock(@org, @owner, ledger_line(@item, @warehouse, 3))
    movement_id = result.movements.sole.id

    assert_raises(ActiveRecord::StatementInvalid) do
      ActiveRecord::Base.transaction(requires_new: true) { StockMovement.where(id: movement_id).update_all(quantity_delta: 300) }
    end
    assert_raises(ActiveRecord::StatementInvalid) do
      ActiveRecord::Base.transaction(requires_new: true) { StockTransaction.where(id: result.stock_transaction.id).delete_all }
    end
    assert_raises(ActiveRecord::ReadOnlyRecord) { result.movements.sole.update!(quantity_delta: 1) }
  end

  test "balances always equal the sum of movements" do
    stock!(@item, @warehouse, 50)
    post_stock(@org, @owner, ledger_line(@item, @warehouse, -7, "usage"))
    post_stock(@org, @owner, [ ledger_line(@item, @warehouse, -10, "transfer_out"), ledger_line(@item, @van, 10, "transfer_in") ], kind: "transfer")
    post_stock(@org, @owner, ledger_line(@item, @van, 3, "correction", mode: :set))

    report = Inventory::Verifier.new(@org).run
    assert report.ok?, report.problems.inspect
    assert_equal 33 + 3, @item.reload.quantity_on_hand
  end

  test "posting publishes a stock_posted notification after commit" do
    events = []
    subscriber = ActiveSupport::Notifications.subscribe("stock_posted.inventory") { |*, payload| events << payload }
    post_stock(@org, @owner, ledger_line(@item, @warehouse, 1))
    assert_equal [ @item.id ], events.sole[:item_ids]
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end
end
