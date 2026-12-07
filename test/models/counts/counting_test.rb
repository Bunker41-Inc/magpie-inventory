require "test_helper"

class Counts::CountingTest < ActiveSupport::TestCase
  setup do
    @org, @owner_user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @bin = create_location(@org, name: "Bin")
    @bolts = create_item(@org, name: "Bolts")
    @nuts = create_item(@org, name: "Nuts")
    stock!(@bolts, @shelf, 10, actor: @owner)
    stock!(@nuts, @shelf, 5, actor: @owner)
    stock!(@nuts, @bin, 2, actor: @owner)
  end

  def start_count(**attrs)
    form = Counts::Create.new(organization: @org, actor: @owner, **attrs)
    assert form.save, form.errors.full_messages.inspect
    form.count
  end

  def entry(count, actor, quantity: 1, mode: "add", uuid: SecureRandom.uuid, **target)
    Counts::RecordEntry.call(count:, actor:, client_uuid: uuid, quantity:, mode:, **target)
  end

  test "starting a count snapshots expected quantities for the scope" do
    count = start_count(scope_kind: "locations", location_ids: [ @shelf.id ])
    assert count.in_progress?
    assert_equal({ [ @bolts.id, @shelf.id ] => 10, [ @nuts.id, @shelf.id ] => 5 },
                 count.lines.to_h { |l| [ [ l.item_id, l.location_id ], l.expected_quantity.to_i ] })
    assert count.snapshot_at.present?
    assert_equal 2, count.lines_count
  end

  test "full counts include every location; archived items are excluded" do
    @nuts.archive!
    count = start_count
    assert_equal [ @bolts.id ], count.lines.pluck(:item_id).uniq
  end

  test "entries add up, set replaces, and duplicate submissions count once" do
    count = start_count
    line = count.lines.find_by!(item: @bolts, location: @shelf)
    entry(count, @owner, line:, quantity: 4, uuid: "a")
    entry(count, @owner, line:, quantity: 4, uuid: "a") # retry
    entry(count, @owner, line:, quantity: 3, uuid: "b")
    assert_equal 7, line.reload.counted_quantity
    entry(count, @owner, line:, quantity: 9, mode: "set", uuid: "c")
    entry(count, @owner, line:, quantity: 1, uuid: "d")
    assert_equal 10, line.reload.counted_quantity
    assert_equal 4, StockCountEntry.where(stock_count: count).count
    assert_equal 10, level(@bolts, @shelf), "counting never changes stock"
  end

  test "scanning a barcode counts the item at the current location" do
    @bolts.item_barcodes.create!(organization: @org, value: "BOLT-1")
    count = start_count
    3.times { entry(count, @owner, code: "BOLT-1", location: @shelf, uuid: SecureRandom.uuid) }
    assert_equal 3, count.lines.find_by!(item: @bolts, location: @shelf).counted_quantity
  end

  test "unknown barcodes are logged and never create stock or lines" do
    count = start_count
    result = entry(count, @owner, code: "MYSTERY", location: @shelf)
    assert_equal :unknown, result.status
    assert_equal "MYSTERY", count.unknown_scans.sole.value
    assert_equal 2 + 1, count.lines.count # nuts@shelf, bolts@shelf, nuts@bin
    assert_equal 0, StockCountEntry.count
  end

  test "items found outside their expected location get a new line inside scope only" do
    count = start_count(scope_kind: "locations", location_ids: [ @shelf.id ])
    result = entry(count, @owner, item: @nuts, location: @shelf, quantity: 1)
    assert result.ok?
    found = entry(count, @owner, item: @bolts, location: @shelf, quantity: 1)
    assert found.ok?
    assert_raises(Counts::OutOfScope) { entry(count, @owner, item: @bolts, location: @bin, quantity: 1) }

    count2 = start_count
    new_line = entry(count2, @owner, item: @bolts, location: @bin, quantity: 2).line
    assert new_line.added_during_count?
    assert_equal 0, new_line.expected_quantity
  end

  test "blind and assigned counts: unassigned members cannot count" do
    counter_user = create_user
    counter = add_member(@org, counter_user, "member")
    outsider = add_member(@org, nil, "member")
    count = start_count(blind: true, assignee_ids: [ counter_user.id ])
    line = count.lines.first
    assert entry(count, counter, line:, quantity: 1).ok?
    assert_raises(Authorization::NotAuthorized) { entry(count, outsider, line:, quantity: 1) }
  end

  test "viewers and members of other organizations cannot count" do
    count = start_count
    viewer = add_member(@org, nil, "viewer")
    _, _, foreign = setup_org
    assert_raises(Authorization::NotAuthorized) { entry(count, viewer, line: count.lines.first) }
    assert_raises(Authorization::NotAuthorized) { entry(count, foreign, line: count.lines.first) }
  end

  test "scenario D: two people count, discrepancies are reviewed, recounted and reconciled" do
    second_user = create_user
    second = add_member(@org, second_user, "member")
    count = start_count(assignee_ids: [ @owner_user.id, second_user.id ])
    bolts_line = count.lines.find_by!(item: @bolts, location: @shelf)
    nuts_shelf = count.lines.find_by!(item: @nuts, location: @shelf)
    nuts_bin = count.lines.find_by!(item: @nuts, location: @bin)

    entry(count, @owner, line: bolts_line, quantity: 6)    # one person counts part of the shelf
    entry(count, second, line: bolts_line, quantity: 3)    # the other counts the rest → 9 (expected 10)
    entry(count, second, line: nuts_shelf, quantity: 5)    # matches
    assert_equal 9, bolts_line.reload.counted_quantity
    assert_equal 2, count.reload.counted_lines_count

    Counts::Workflow.submit!(count:, actor: second)
    assert count.reload.in_review?

    analysis = Counts::Analysis.for(count)
    bolts_row = analysis.rows.find { |r| r.line == bolts_line }
    assert_equal(-1, bolts_row.variance)
    assert bolts_row.needs_attention?
    assert_raises(Counts::UnresolvedLines) { Counts::Complete.call(count:, actor: @owner) }

    # Reviewer asks for a recount of bolts; the counter finds all 10.
    Counts::Workflow.request_recount!(count:, actor: @owner, lines: [ bolts_line ], note: "Check the top shelf")
    assert count.reload.in_progress?
    assert_nil bolts_line.reload.counted_quantity
    entry(count, second, line: bolts_line, quantity: 10, mode: "set")
    entry(count, second, line: nuts_bin, quantity: 1)      # 1 of 2 nuts in the bin
    Counts::Workflow.submit!(count:, actor: second)

    row = Counts::Analysis.for(count.reload).rows.find { |r| r.line == nuts_bin.reload }
    Counts::Workflow.resolve!(count:, actor: @owner, line: row.line, resolution: "adjust", note: "One went missing")
    Counts::Complete.call(count:, actor: @owner)

    assert count.reload.completed?
    assert_equal 10, level(@bolts, @shelf)
    assert_equal 5, level(@nuts, @shelf)
    assert_equal 1, level(@nuts, @bin)
    txn = count.completion_transaction
    assert_equal "count", txn.kind
    assert_equal [ -1 ], txn.stock_movements.map { |m| m.quantity_delta.to_i }
    assert_equal count, txn.source
    assert Inventory::Verifier.new(@org).run.ok?

    # Completed counts are immutable.
    assert_raises(ActiveRecord::RecordInvalid) { count.update!(name: "changed") }
    assert_raises(Counts::Conflict) { entry(count, second, line: bolts_line) }
  end

  test "scenario E: a movement during the count is preserved, not overwritten" do
    count = start_count(scope_kind: "locations", location_ids: [ @shelf.id ])
    line = count.lines.find_by!(item: @bolts, location: @shelf)

    # 3 bolts are used BEFORE the counter reaches the shelf; the counter finds 7.
    post_stock(@org, @owner, ledger_line(@bolts, @shelf, -3, "usage"))
    entry(count, @owner, line:, quantity: 7)
    # After counting, 5 more are received. Live stock is now 12.
    post_stock(@org, @owner, ledger_line(@bolts, @shelf, 5, "receipt"))

    Counts::Workflow.submit!(count:, actor: @owner)
    row = Counts::Analysis.for(count).rows.find { |r| r.line == line }
    assert_equal(-3, row.moved_before_count)
    assert_equal 7, row.book_at_count
    assert_equal 0, row.variance, "the count matches the books at the time of counting"
    assert_equal 5, row.moved_after_count

    Counts::Complete.call(count:, actor: @owner)
    assert_equal 12, level(@bolts, @shelf), "the receipt after counting is kept"
  end

  test "a movement while a line is being counted needs a decision" do
    count = start_count(scope_kind: "locations", location_ids: [ @shelf.id ])
    line = count.lines.find_by!(item: @bolts, location: @shelf)
    entry(count, @owner, line:, quantity: 4)
    post_stock(@org, @owner, ledger_line(@bolts, @shelf, -2, "usage"))
    entry(count, @owner, line:, quantity: 4)
    Counts::Workflow.submit!(count:, actor: @owner)

    row = Counts::Analysis.for(count).rows.find { |r| r.line == line }
    assert row.moved_while_counting
    assert row.needs_attention?
  end

  test "uncounted lines are kept unless the reviewer chooses to zero them" do
    count = start_count(scope_kind: "locations", location_ids: [ @shelf.id ])
    entry(count, @owner, line: count.lines.find_by!(item: @bolts), quantity: 10)
    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Complete.call(count:, actor: @owner, uncounted_policy: "zero")
    assert_equal 10, level(@bolts, @shelf)
    assert_equal 0, level(@nuts, @shelf)
    assert_equal 2, level(@nuts, @bin), "outside the count's scope"
  end

  test "only approvers can complete; completion is idempotent" do
    member = add_member(@org, nil, "member")
    count = start_count
    count.lines.each { |l| entry(count, @owner, line: l, quantity: l.expected_quantity.to_i) }
    Counts::Workflow.submit!(count:, actor: @owner)
    assert_raises(Authorization::NotAuthorized) { Counts::Complete.call(count:, actor: member) }
    Counts::Complete.call(count:, actor: @owner)
    assert_raises(Counts::InvalidTransition) { Counts::Complete.call(count:, actor: @owner) }
    assert_nil count.reload.completion_transaction, "no differences, no stock transaction"
  end

  test "voiding requires a reason and leaves stock untouched" do
    count = start_count
    assert_raises(Counts::Error) { Counts::Workflow.void!(count:, actor: @owner, reason: "") }
    Counts::Workflow.void!(count:, actor: @owner, reason: "Started by mistake")
    assert count.reload.voided?
    error = assert_raises(Counts::Conflict) { Counts::Workflow.submit!(count:, actor: @owner) } # a conflict offline (ADR-057)
    assert_equal "This count was cancelled.", error.message
  end

  test "offline entries use skew-corrected device time" do
    count = start_count
    count.update_columns(started_at: 1.hour.ago)
    line = count.lines.first
    server_now = Inventory::Clock.now
    device_offset = -2.hours # the device clock is two hours behind
    recorded = server_now - 5.minutes + device_offset
    sent = server_now + device_offset
    result = Counts::RecordEntry.call(count:, actor: @owner, client_uuid: "off-1", line:, quantity: 1, source: "offline",
                                      recorded_at: recorded.iso8601(3), sent_at: sent.iso8601(3))
    assert_in_delta (server_now - 5.minutes).to_f, result.entry.recorded_at.to_f, 2
  end

  test "serialized items are counted by unique serial and reconciled unit by unit" do
    @org.update!(features: %w[serials])
    saw = create_item(@org, name: "Saw", item_type: "equipment", serialized: true)
    units = %w[S1 S2 S3].map { |s| saw.item_units.create!(organization: @org, serial_number: s, status: "retired") }
    units.each { |u| post_stock(@org, @owner, ledger_line(saw, @shelf, 1, "initial", item_unit: u)) }

    count = start_count(scope_kind: "items", item_ids: [ saw.id ])
    2.times { entry(count, @owner, code: "S1", location: @shelf) } # duplicate scan of one unit
    entry(count, @owner, code: "S2", location: @shelf)
    line = count.lines.sole
    assert_equal 2, line.reload.counted_quantity

    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Workflow.resolve!(count:, actor: @owner, line:, resolution: "adjust")
    Counts::Complete.call(count:, actor: @owner)
    assert_equal "lost", units[2].reload.status
    assert_equal 2, level(saw, @shelf)
    assert Inventory::Verifier.new(@org).run.ok?
  end
end
