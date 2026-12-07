require "test_helper"

class AdjustmentApprovalTest < ActiveSupport::TestCase
  setup do
    @org, @owner_user, @owner = setup_org
    @org.update!(require_adjustment_approval: true)
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    stock!(@item, @shelf, 10, actor: @owner)
    @member = add_member(@org, nil, "member")
    @manager = add_member(@org, nil, "manager")
  end

  def adjust(actor:, change: "remove", quantity: "3", reason: nil, key: SecureRandom.uuid, item: @item, location: @shelf, **attrs)
    reason ||= { "add" => "receipt", "remove" => "usage", "set" => nil }[change]
    adjustment = Inventory::Adjustment.new(change:, quantity:, reason:, note: attrs.delete(:note), **attrs)
    adjustment.organization, adjustment.actor, adjustment.item, adjustment.location = @org, actor, item, location
    adjustment.idempotency_key = key
    adjustment.unit_ids = attrs[:unit_ids] if attrs.key?(:unit_ids)
    adjustment
  end

  def approve(request, actor: @manager, note: nil) = Inventory::AdjustmentApproval.approve!(request:, actor:, note:)

  test "approval is off by default" do
    @org.update!(require_adjustment_approval: false)
    a = adjust(actor: @member)
    assert a.save
    assert_not a.pending_approval?
    assert_equal 7, level(@item, @shelf)
  end

  test "members' changes wait for approval and approvers are told; approvers' changes apply directly" do
    a = adjust(actor: @member, quantity: "4", note: "Torn box")
    assert a.save, a.errors.full_messages.to_sentence
    assert a.pending_approval?
    request = a.request
    assert_equal 10, level(@item, @shelf), "nothing changes before approval"
    assert_equal [ "pending", "remove", BigDecimal("10"), BigDecimal("-4"), "usage", "Torn box", "web" ],
                 [ request.status, request.change, request.quantity_before, request.quantity_change, request.reason, request.note, request.source ]
    assert_match(/\AADJ-\d{6}\z/, request.reference)

    notified = Notification.where(kind: "approval_needed").pluck(:user_id)
    assert_includes notified, @manager.user_id
    assert_includes notified, @owner_user.id
    assert_not_includes notified, @member.user_id

    b = adjust(actor: @manager, quantity: "1")
    assert b.save
    assert_not b.pending_approval?
    assert_equal 9, level(@item, @shelf)

    approve(request)
    assert_not Notification.exists?(kind: "approval_needed", read_at: nil), "decided: nobody's bell still asks for it"
  end

  test "a threshold lets small changes through" do
    @org.update!(adjustment_approval_threshold: 5)
    small = adjust(actor: @member, quantity: "5")
    assert small.save
    assert_not small.pending_approval?
    assert_equal 5, level(@item, @shelf)

    large = adjust(actor: @member, change: "add", quantity: "6")
    assert large.save
    assert large.pending_approval?
  end

  test "submitting twice with the same key records one request" do
    first = adjust(actor: @member, key: "form-1")
    second = adjust(actor: @member, key: "form-1")
    assert first.save
    assert second.save
    assert_equal first.request, second.request
    assert second.request_replayed
    assert_equal 1, @org.adjustment_requests.count
  end

  test "approving posts once, attributed to the approver and linked to the request" do
    a = adjust(actor: @member, quantity: "4", note: "Torn box")
    a.save
    request = approve(a.request, note: "Checked the shelf")

    assert request.approved?
    assert_equal 6, level(@item, @shelf)
    txn = request.stock_transaction
    assert_equal @manager.user_id, txn.user_id
    assert_equal request, txn.source
    assert_match "Requested by #{@member.user.name} (#{request.reference})", txn.note
    assert_equal request.id, txn.metadata["adjustment_request_id"]
    assert_equal "Checked the shelf", request.decision_note
    assert_equal @member.user_id, Notification.find_by!(kind: "approval_decided").user_id

    error = assert_raises(Inventory::AdjustmentApproval::Error) { approve(request.reload) }
    assert_match "already approved", error.message
    assert_equal 6, level(@item, @shelf)
    assert Inventory::Verifier.new(@org).run.ok?
  end

  test "a set request applies the difference, keeping stock that moved while it waited" do
    a = adjust(actor: @member, change: "set", quantity: "8", note: "Recounted", expected_quantity: "10")
    assert a.save, a.errors.full_messages.to_sentence
    assert_equal BigDecimal("-2"), a.request.quantity_change

    stock!(@item, @shelf, 5, actor: @owner) # a delivery arrives meanwhile: 15
    assert_equal BigDecimal("13"), a.request.projected_quantity
    approve(a.request)
    assert_equal 13, level(@item, @shelf), "the delivery is kept; the correction of −2 is applied"
  end

  test "a set request based on a number that has moved on is refused" do
    a = adjust(actor: @member, change: "set", quantity: "8", note: "Recounted", expected_quantity: "9")
    assert_not a.save
    assert_match "since you last looked", a.errors.full_messages.to_sentence
    assert_equal 0, @org.adjustment_requests.count
  end

  test "people can't approve their own requests unless the organization allows it" do
    a = adjust(actor: @member)
    a.save
    @member.update!(role: @org.roles.find_by!(key: "manager")) # promoted while it waited
    @member.reset_permission_cache!
    error = assert_raises(Inventory::AdjustmentApproval::Error) { approve(a.request, actor: @member) }
    assert_match "Someone else", error.message

    @org.update!(allow_self_approval: true)
    assert approve(a.request.reload, actor: @member).approved?
  end

  test "approvers limited to other locations can't approve and aren't notified" do
    back = create_location(@org, name: "Back room")
    restricted = add_member(@org, nil, "manager", locations: [ back ])
    a = adjust(actor: @member)
    a.save
    assert_not_includes Notification.where(kind: "approval_needed").pluck(:user_id), restricted.user_id
    assert_raises(Authorization::NotAuthorized) { approve(a.request, actor: restricted) }
    assert_raises(Authorization::NotAuthorized) { approve(a.request, actor: add_member(@org, nil, "member")) }
    assert a.request.reload.pending?
  end

  test "rejecting needs a reason and leaves stock alone; only the requester can withdraw" do
    a = adjust(actor: @member)
    a.save
    assert_raises(Inventory::AdjustmentApproval::Error) { Inventory::AdjustmentApproval.reject!(request: a.request, actor: @manager, reason: " ") }
    request = Inventory::AdjustmentApproval.reject!(request: a.request, actor: @manager, reason: "Count it again first")
    assert request.rejected?
    assert_equal "Count it again first", request.decision_note
    assert_equal 10, level(@item, @shelf)
    assert_equal @member.user_id, Notification.find_by!(kind: "approval_decided").user_id

    b = adjust(actor: @member)
    b.save
    assert_raises(Authorization::NotAuthorized) { Inventory::AdjustmentApproval.cancel!(request: b.request, actor: @manager) }
    assert Inventory::AdjustmentApproval.cancel!(request: b.request, actor: @member).cancelled?
    assert_raises(Inventory::AdjustmentApproval::Error) { approve(b.request.reload) }
  end

  test "approval fails cleanly when the stock is no longer there" do
    a = adjust(actor: @member, quantity: "8")
    a.save
    adjust(actor: @manager, quantity: "5").save # 5 left
    error = assert_raises(Inventory::AdjustmentApproval::Error) { approve(a.request) }
    assert_match "5 ea available, 8 ea requested", error.message
    assert a.request.reload.pending?, "the request stays open so the approver can reject it"
    assert_equal 5, level(@item, @shelf)
  end

  test "requests are checked when submitted, not only when approved" do
    too_many = adjust(actor: @member, quantity: "11")
    assert_not too_many.save
    assert_match "10 ea available, 11 ea requested", too_many.errors.full_messages.to_sentence

    other = create_location(@org, name: "Elsewhere")
    limited = add_member(@org, nil, "member", locations: [ other ])
    forbidden = adjust(actor: limited)
    assert_not forbidden.save
    assert_match "permission", forbidden.errors.full_messages.to_sentence

    assert_equal 0, @org.adjustment_requests.count
  end

  test "serial-numbered and lot-tracked requests are created on approval" do
    saw = create_item(@org, name: "Saw", item_type: "equipment", serialized: true)
    a = adjust(actor: @member, item: saw, change: "add", quantity: nil, serial_numbers: "SAW-1\nSAW-2")
    assert a.save, a.errors.full_messages.to_sentence
    assert_equal [ %w[SAW-1 SAW-2], BigDecimal(2) ], [ a.request.serial_numbers, a.request.quantity_change ]
    assert_empty saw.item_units, "serial numbers are created only when approved"
    approve(a.request)
    assert_equal %w[SAW-1 SAW-2], saw.item_units.in_stock.where(location: @shelf).order(:serial_number).pluck(:serial_number)

    milk = create_item(@org, name: "Milk", track_lots: true)
    b = adjust(actor: @member, item: milk, change: "add", quantity: "6", lot_number: "L-77", lot_expires_on: Date.current + 30)
    assert b.save, b.errors.full_messages.to_sentence
    assert_empty milk.lots
    approve(b.request)
    lot = milk.lots.sole
    assert_equal [ "L-77", Date.current + 30 ], [ lot.number, lot.expires_on ]
    assert_equal 6, level(milk, @shelf, lot:)
  end

  test "starting stock on a new item waits for approval" do
    result = Items::Create.call(organization: @org, actor: @member, attributes: { name: "Helmets" }, initial_quantity: "12",
                                location: @shelf, idempotency_key: SecureRandom.uuid)
    assert result.success?
    item = result.item
    assert_equal 0, item.reload.quantity_on_hand
    request = result.adjustment_request
    assert_equal [ "item_create", "initial", BigDecimal(12) ], [ request.source, request.reason, request.quantity_change ]
    approve(request)
    assert_equal 12, item.reload.quantity_on_hand
  end

  test "approving several at once: oldest first, failures stay waiting, one message per requester" do
    other = add_member(@org, nil, "member")
    first, second, third = 3.times.map { a = adjust(actor: @member, quantity: "4"); a.save; a.request }
    found = adjust(actor: other, change: "add", quantity: "1").tap(&:save).request
    rejected = adjust(actor: other, quantity: "1").tap(&:save).request
    Inventory::AdjustmentApproval.reject!(request: rejected, actor: @manager, reason: "No")
    earlier = Notification.where(kind: "approval_decided").pluck(:id)

    result = Inventory::AdjustmentApproval.approve_many!(requests: [ rejected, found, third, second, first ].map(&:reload),
                                                         actor: @manager, note: "Weekly review")

    assert_equal [ first, second, found ], result.approved, "oldest first, so the first two get the stock"
    assert_equal [ third, rejected ], result.failed.map(&:first)
    assert_match "2 ea available, 4 ea requested", result.failed.first.last
    assert_match "already rejected", result.failed.last.last
    assert third.reload.pending?
    assert_equal 3, level(@item, @shelf) # 10 - 4 - 4 + 1
    assert_equal [ "Weekly review" ] * 3, result.approved.map { |r| r.reload.decision_note }
    assert_equal 3, result.approved.map(&:stock_transaction_id).uniq.size, "each request posts its own ledger transaction"
    assert_equal 3, AuditEvent.where(action: "adjustment_request.approved").count

    sent = Notification.where(kind: "approval_decided").where.not(id: earlier)
    assert_equal [ @member.user_id, other.user_id ].sort, sent.pluck(:user_id).sort, "one notification each"
    grouped = sent.find_by!(user_id: @member.user_id)
    assert_match "approved 2 of your stock requests", grouped.title
    assert_includes grouped.body, first.reference
    assert_includes grouped.body, second.reference
    assert_includes sent.find_by!(user_id: other.user_id).title, found.reference
  end

  test "approving several skips requests the approver may not decide" do
    back = create_location(@org, name: "Back room")
    restricted = add_member(@org, nil, "manager", locations: [ back ])
    request = adjust(actor: @member).tap(&:save).request
    result = Inventory::AdjustmentApproval.approve_many!(requests: [ request ], actor: restricted)
    assert_empty result.approved
    assert_match "can't approve stock changes at Shelf", result.failed.sole.last
    assert request.reload.pending?
  end

  test "status changes are published to subscribed webhooks" do
    endpoint = @org.webhook_endpoints.create!(url: "https://93.184.216.34/hook", events: [ "adjustment_request.status_changed" ])
    a = adjust(actor: @member)
    a.save
    approve(a.request)
    statuses = endpoint.deliveries.order(:id).map { |d| d.payload.dig("data", "status") }
    assert_equal %w[pending approved], statuses
  end

  test "deleting an item that never held stock removes its unapplied requests" do
    result = Items::Create.call(organization: @org, actor: @member, attributes: { name: "Typo" }, initial_quantity: "3",
                                location: @shelf, idempotency_key: SecureRandom.uuid)
    result.item.destroy!
    assert_equal 0, @org.adjustment_requests.count
  end
end
