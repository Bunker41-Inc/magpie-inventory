require "test_helper"

class WorkflowsTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[checkouts purchasing pick_lists serials])
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van")
  end

  test "scenario G: a serialized tool is checked out, returned later, and its history is complete" do
    drill = create_item(@org, name: "Hammer drill", item_type: "equipment", serialized: true)
    unit = drill.item_units.create!(organization: @org, serial_number: "HD-7", status: "retired")
    post_stock(@org, @owner, ledger_line(drill, @shop, 1, "initial", item_unit: unit))
    worker = @org.people.create!(name: "Sam Ortiz")

    form = Checkouts::CheckOut.new(organization: @org, actor: @owner, item: drill, location: @shop, item_unit: unit, person: worker,
                                   due_at: 3.days.from_now, idempotency_key: "co-1")
    assert form.save, form.errors.full_messages.inspect
    checkout = form.checkout
    assert_equal "checked_out", unit.reload.status
    assert_equal 0, level(drill, @shop)
    assert_includes worker.open_checkouts, checkout

    # Double submit returns the same checkout.
    again = Checkouts::CheckOut.new(organization: @org, actor: @owner, item: drill, location: @shop, item_unit: unit, person: worker, idempotency_key: "co-1")
    assert again.save
    assert_equal checkout.id, again.checkout.id

    travel 5.days do
      Alerts::Evaluator.daily(@org)
      assert @org.alerts.open.exists?(kind: "checkout_overdue")
      checkin = Checkouts::CheckIn.new(checkout:, actor: @owner, location: @shop, condition: "good", idempotency_key: "ci-1")
      assert checkin.save, checkin.errors.full_messages.inspect
    end
    assert_equal "returned", checkout.reload.status
    assert_equal "in_stock", unit.reload.status
    assert_equal 1, level(drill, @shop)
    assert_equal %w[checkout return], drill.stock_movements.order(:id).last(2).map(&:reason)
    Alerts::Evaluator.daily(@org)
    assert_not @org.alerts.open.exists?(kind: "checkout_overdue")
  end

  test "partial returns and losses of quantity checkouts" do
    rope = create_item(@org, name: "Rope (m)")
    stock!(rope, @shop, 10, actor: @owner)
    nobody = Checkouts::CheckOut.new(organization: @org, actor: @owner, item: rope, location: @shop, quantity: "6", idempotency_key: "c")
    assert_not nobody.save
    assert_includes nobody.errors.full_messages, "Choose who it's going to"
    form = Checkouts::CheckOut.new(organization: @org, actor: @owner, item: rope, location: @shop, person: @org.people.create!(name: "Bridge crew"),
                                   quantity: "6", idempotency_key: "c")
    assert form.save
    checkout = form.checkout
    Checkouts::CheckIn.new(checkout:, actor: @owner, quantity: "4", idempotency_key: "r1").save
    assert_equal "partially_returned", checkout.reload.status
    lost = Checkouts::CheckIn.new(checkout:, actor: @owner, quantity: "2", outcome: "lost", idempotency_key: "r2")
    assert lost.save
    assert_equal "returned", checkout.reload.status
    assert_equal 8, level(rope, @shop)
    bad = Checkouts::CheckIn.new(checkout:, actor: @owner, quantity: "1", idempotency_key: "r3")
    assert_not bad.save
  end

  test "scenario H: purchase order needs approval, arrives in two shipments, stock updates exactly once per receipt" do
    @org.update!(po_approval_required: true)
    vendor = @org.vendors.create!(name: "Acme Supply")
    gloves = create_item(@org, name: "Gloves", min_quantity: 5)
    approver_user = create_user
    approver = add_member(@org, approver_user, "manager")
    buyer = add_member(@org, nil, "manager")
    po = @org.purchase_orders.create!(vendor:, created_by: buyer.user, ship_to_location: @shop)
    line = po.lines.create!(organization: @org, item: gloves, quantity_ordered: 10, unit_cost: "3.50", units_per_package: 12)

    Purchasing::Workflow.submit!(po:, actor: buyer)
    assert po.reload.pending_approval?
    assert_raises(Purchasing::Error) { Purchasing::Workflow.mark_ordered!(po:, actor: buyer) }
    assert_raises(Purchasing::Error) { Purchasing::Workflow.approve!(po:, actor: buyer) } # no self-approval
    assert Notification.exists?(user: approver_user, kind: "approval_needed", read_at: nil)
    Purchasing::Workflow.approve!(po:, actor: approver)
    assert_not Notification.exists?(kind: "approval_needed", url_path: "/purchase_orders/#{po.id}", read_at: nil),
               "once approved, nobody's bell still says it needs approval"
    Purchasing::Workflow.mark_ordered!(po:, actor: buyer)

    first = Purchasing::Receive.call(po:, actor: buyer, location: @shop, quantities: { line.id => "4" }, idempotency_key: "rcv-1")
    retry_result = Purchasing::Receive.call(po:, actor: buyer, location: @shop, quantities: { line.id => "4" }, idempotency_key: "rcv-1")
    assert retry_result.replayed
    assert_equal first.receipt.id, retry_result.receipt.id
    assert_equal 48, level(gloves, @shop), "4 boxes × 12"
    assert po.reload.partially_received?
    assert_equal BigDecimal("0.2917"), gloves.reload.cost, "cost per stock unit, stored to 4 decimal places"

    assert_raises(Purchasing::Error) { Purchasing::Receive.call(po:, actor: buyer, location: @shop, quantities: { line.id => "7" }, idempotency_key: "rcv-x") }
    Purchasing::Receive.call(po:, actor: buyer, location: @shop, quantities: { line.id => "6" }, idempotency_key: "rcv-2")
    assert po.reload.received?
    assert_equal 120, level(gloves, @shop)
    assert_equal 2, po.receipts.count
    assert Inventory::Verifier.new(@org).run.ok?
    Purchasing::Workflow.close!(po:, actor: buyer)
    assert po.reload.closed?
  end

  test "reorder suggestions account for stock already on order" do
    vendor = @org.vendors.create!(name: "V")
    screws = create_item(@org, name: "Screws", min_quantity: 10, reorder_quantity: 50, vendor:)
    stock!(screws, @shop, 4, actor: @owner)
    suggestions = Purchasing::ReorderSuggestions.new(@org).call
    assert_equal 50, suggestions.sole.suggested
    pos = Purchasing::ReorderSuggestions.new(@org).create_drafts!(actor: @owner, item_ids: [ screws.id ])
    assert_equal 1, pos.size
    assert_empty Purchasing::ReorderSuggestions.new(@org).call, "50 on order covers the shortfall"
  end

  test "pick lists reserve, pick with validation, and deduct on completion" do
    cable = create_item(@org, name: "Cable")
    stock!(cable, @shop, 10, actor: @owner)
    list = @org.pick_lists.create!(name: "Order 1001", created_by: @user)
    line = list.lines.create!(item: cable, location: @shop, quantity_requested: 6)
    Picking::Workflow.ready!(list:, actor: @owner)
    assert_equal 6, Reservation.reserved_quantity(cable, @shop)
    assert_equal 10, level(cable, @shop), "reserving doesn't change stock"

    Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 3)
    Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 2)
    assert_raises(Picking::Error) { Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 5) }
    Picking::Workflow.complete!(list:, actor: @owner, shortage_reason: "Damaged reel")
    assert list.reload.completed?
    assert_equal 5, level(cable, @shop)
    assert_equal "Damaged reel", line.reload.shortage_reason
    assert_equal 0, Reservation.reserved_quantity(cable, @shop)
    assert_equal "pick", list.completion_transaction.stock_movements.sole.reason
  end

  test "pick lists can move stock instead of deducting" do
    kit = create_item(@org, name: "Kit")
    stock!(kit, @shop, 3, actor: @owner)
    list = @org.pick_lists.create!(name: "Load van", outcome: "move", destination_location: @van)
    line = list.lines.create!(item: kit, location: @shop, quantity_requested: 2)
    Picking::Workflow.ready!(list:, actor: @owner)
    Picking::Workflow.pick!(list:, actor: @owner, line:, quantity: 2, mode: "set")
    Picking::Workflow.complete!(list:, actor: @owner)
    assert_equal 1, level(kit, @shop)
    assert_equal 2, level(kit, @van)
  end

  test "low stock alerts open once, notify once, and resolve themselves" do
    bolts = create_item(@org, name: "Bolts", min_quantity: 5)
    stock!(bolts, @shop, 10, actor: @owner)
    post_stock(@org, @owner, ledger_line(bolts, @shop, -6, "usage"))
    Alerts::Evaluator.check_stock(@org, [ bolts.id ])
    Alerts::Evaluator.check_stock(@org, [ bolts.id ])
    assert_equal 1, @org.alerts.open.where(kind: "low_stock").count
    assert_equal 1, Notification.where(user: @user, kind: "low_stock").count

    post_stock(@org, @owner, ledger_line(bolts, @shop, -4, "usage"))
    Alerts::Evaluator.check_stock(@org, [ bolts.id ])
    assert @org.alerts.open.exists?(kind: "out_of_stock")
    assert_not @org.alerts.open.exists?(kind: "low_stock")

    post_stock(@org, @owner, ledger_line(bolts, @shop, 20, "receipt"))
    Alerts::Evaluator.check_stock(@org, [ bolts.id ])
    assert_empty @org.alerts.open
  end

  test "stock posts enqueue alert checks" do
    bolts = create_item(@org, name: "Bolts", min_quantity: 5)
    assert_enqueued_with(job: StockAlertsJob) { stock!(bolts, @shop, 2, actor: @owner) }
  end

  test "notification preferences are respected" do
    membership = @user.membership_for(@org)
    membership.update!(notification_preferences: { "low_stock" => [] })
    Alerts::Notifier.deliver(organization: @org, users: [ @user ], kind: "low_stock", title: "x")
    assert_equal 0, Notification.where(user: @user).count
    membership.update!(notification_preferences: { "low_stock" => %w[in_app email], "email_frequency" => "immediate" })
    assert_enqueued_emails(1) { Alerts::Notifier.deliver(organization: @org, users: [ @user ], kind: "low_stock", title: "y") }
  end

  test "push alone still notifies once push is set up, and never by email" do
    membership = @user.membership_for(@org)
    membership.update!(notification_preferences: { "approval_decided" => %w[push], "email_frequency" => "daily" })
    Alerts::Notifier.deliver(organization: @org, users: [ @user ], kind: "approval_decided", title: "Not set up")
    assert_equal 0, Notification.where(user: @user).count, "push isn't set up: nothing to send it with"

    configured = Alerts::Push.method(:configured?)
    Alerts::Push.define_singleton_method(:configured?) { true }
    begin
      assert_enqueued_with(job: PushDeliveryJob) do
        assert_no_enqueued_emails { Alerts::Notifier.deliver(organization: @org, users: [ @user ], kind: "approval_decided", title: "Set up") }
      end
    ensure
      Alerts::Push.define_singleton_method(:configured?, configured)
    end
    assert_equal [ "Set up" ], Notification.where(user: @user).pluck(:title)
    assert_no_enqueued_emails { NotificationDigestJob.perform_now }
  end

  test "a job reference is kept on the stock change, tidied, at most 60 characters, and part of what a retry must match (ADR-064)" do
    pipe = create_item(@org, name: "Pipe", cost: "4.00")
    stock!(pipe, @shop, 10, actor: @owner)
    used = post_stock(@org, @owner, ledger_line(pipe, @shop, -3, "usage"), key: "used", job_reference: "  RO   4512 ")
    assert_equal "RO 4512", used.stock_transaction.job_reference
    assert post_stock(@org, @owner, ledger_line(pipe, @shop, -3, "usage"), key: "used", job_reference: "RO 4512").replayed?
    assert_raises(Inventory::Ledger::IdempotencyConflict) { post_stock(@org, @owner, ledger_line(pipe, @shop, -3, "usage"), key: "used", job_reference: "RO 4513") }
    assert_raises(Inventory::Ledger::InvalidLine) { post_stock(@org, @owner, ledger_line(pipe, @shop, -1, "usage"), job_reference: "R" * 61) }
    assert_nil post_stock(@org, @owner, ledger_line(pipe, @shop, -1, "usage"), job_reference: " ").stock_transaction.job_reference
    assert_equal 6, level(pipe, @shop)
  end
end
