require "test_helper"

# Undo in the toast (ADR-076): after Use, Waste, Move, Update stock, Use kit and Check out, for 30 seconds, to the
# person who made the change. Undoing records reversals (the ledger is append-only) and an audit entry, and says what
# it put back. It never gets round approval rules, someone else's change, or stock that has moved on since.
class UndoTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org(features: %w[checkouts purchasing])
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van")
    @gloves = create_item(@org, name: "Gloves")
    stock!(@gloves, @shop, 10, actor: @owner)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def use!(item = @gloves, quantity: "2", from: @shop, **extra)
    post usage_path(org), params: { item_id: item.id, quantity:, location_id: from.id, idempotency_key: SecureRandom.uuid, **extra }
    assert_redirected_to usage_path(org)
    flash[:undo]
  end

  def undo!(offer, back: "/o/#{@org.slug}/use")
    post undo_path(org), params: { token: offer["token"], return_to: back }
  end

  test "Use offers Undo in its toast for 30 seconds; Undo puts it back with a reversal and an audit entry" do
    offer = use!
    assert_equal [ @gloves.id ], offer["items"]
    follow_redirect!
    assert_select ".toast[data-controller='toast undo'][data-toast-timeout-value='30000'][data-undo-seconds-value='30']" do
      assert_select "[data-toast-message]", text: "Used 2 ea of Gloves."
      assert_select "form[action=?] button", undo_path(org), text: "Undo"
    end
    assert_equal 8, level(@gloves, @shop)

    undo!(offer)
    assert_redirected_to "/o/#{@org.slug}/use"
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undone. Put back 2 ea of Gloves at Shop."
    assert_select ".toast form[action=?]", undo_path(org), count: 0, message: "an undo isn't offered again"
    assert_equal 10, level(@gloves, @shop)

    used = @org.stock_transactions.joins(:stock_movements).find_by!(stock_movements: { reason: "usage" })
    reversal = used.reversal
    assert_equal "reversal", reversal.kind
    assert_equal "Undone by #{@user.name}", reversal.note
    assert_equal @user, reversal.user
    assert_equal [ 2 ], reversal.stock_movements.map(&:quantity_delta)
    assert_equal 2, used.stock_movements.count + reversal.stock_movements.count, "the original is still there, untouched"
    audit = AuditEvent.find_by!(organization: @org, action: "stock.undone")
    assert_equal @user, audit.user
    assert_equal used, audit.auditable
    assert_match "Undone by #{@user.name}: Put back 2 ea of Gloves at Shop.", audit.data["note"]

    undo!(offer)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "That's already been undone."
    assert_equal 10, level(@gloves, @shop)
  end

  test "only the person who made the change can undo it, and only within the 30 seconds" do
    offer = use!
    colleague = create_user
    add_member(@org, colleague, "manager")
    sign_in colleague
    undo!(offer)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Only the person who made a change can undo it."
    assert_equal 8, level(@gloves, @shop)

    sign_in @user
    travel 46.seconds do
      undo!(offer)
      follow_redirect!
      assert_select ".toast [data-toast-message]", text: /\AToo late to undo/
    end
    assert_equal 8, level(@gloves, @shop)

    post undo_path(org), params: { token: "#{offer['token']}x", return_to: "/o/#{@org.slug}/use" }
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: /\AToo late to undo/, message: "a token that's been tampered with undoes nothing"
  end

  test "it isn't undone once anything else has changed that stock" do
    offer = use!
    use!(quantity: "1")
    undo!(offer)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Gloves at Shop has changed since, so undoing would be wrong. Put it right on Update stock."
    assert_equal 7, level(@gloves, @shop)

    tape = create_item(@org, name: "Tape")
    stock!(tape, @shop, 5, actor: @owner)
    offer = use!(tape, quantity: "1")
    stock!(@gloves, @shop, 1, actor: @owner) # another item at the same place doesn't matter
    undo!(offer)
    assert_equal 5, level(tape, @shop)
  end

  test "Waste, Move, Update stock and brought back unused are undone too" do
    post waste_path(org), params: { item_id: @gloves.id, quantity: "3", location_id: @shop.id, reason: "loss", idempotency_key: SecureRandom.uuid }
    undo!(flash[:undo], back: "/o/#{@org.slug}/waste")
    assert_equal 10, level(@gloves, @shop)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undone. Put back 3 ea of Gloves at Shop."

    post transfers_path(org.merge(item_id: @gloves.id)), params: { idempotency_key: SecureRandom.uuid, from_location_id: @shop.id, to_location_id: @van.id, transfer: { quantity: "4" } }
    assert_equal [ 6, 4 ], [ level(@gloves, @shop), level(@gloves, @van) ]
    undo!(flash[:undo])
    assert_equal [ 10, 0 ], [ level(@gloves, @shop), level(@gloves, @van) ]
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undone. Moved 4 ea of Gloves back to Shop."

    post adjustments_path(org.merge(item_id: @gloves.id)), params: { idempotency_key: SecureRandom.uuid, location_id: @shop.id, adjustment: { change: "add", quantity: "5", reason: "found" } }
    assert_equal 15, level(@gloves, @shop)
    undo!(flash[:undo])
    assert_equal 10, level(@gloves, @shop)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undone. Took 5 ea of Gloves back out of Shop."

    use!(quantity: "2", returned: "1")
    assert_equal 12, level(@gloves, @shop)
    undo!(flash[:undo])
    assert_equal 10, level(@gloves, @shop)
  end

  test "a check-out undone puts the stock back and is no longer out" do
    wrench = create_item(@org, name: "Torque wrench")
    stock!(wrench, @shop, 2, actor: @owner)
    raj = @org.people.create!(name: "Raj Patel")
    post checkouts_path(org.merge(item_id: wrench.id)), params: { idempotency_key: SecureRandom.uuid, location_id: @shop.id, holder: "person:#{raj.id}", checkout: { quantity: "1" } }
    checkout = @org.checkouts.sole
    assert_redirected_to checkout_path(checkout, **org)
    assert_equal 1, level(wrench, @shop)

    undo!(flash[:undo], back: "/o/#{@org.slug}/checkouts/#{checkout.id}")
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undone. Put back 1 ea of Torque wrench at Shop. It's no longer checked out to Raj Patel."
    assert_select ".badge-neutral", text: "Undone"
    assert_equal 2, level(wrench, @shop)
    assert_equal "undone", checkout.reload.status
    assert_not @org.checkouts.open.exists?
    get checkouts_path(**org, tab: "returned")
    assert_select "a", text: "Torque wrench", count: 0
  end

  test "a kit is undone as a whole" do
    tape = create_item(@org, name: "Tape")
    stock!(tape, @van, 5, actor: @owner)
    kit = @org.kits.create!(name: "Service", lines_attributes: [ { item_id: @gloves.id, quantity: 2 }, { item_id: tape.id, quantity: 1 } ])
    post usage_path(org), params: { kit_id: kit.id, idempotency_key: SecureRandom.uuid }
    assert_equal [ 8, 4 ], [ level(@gloves, @shop), level(tape, @van) ]
    undo!(flash[:undo])
    assert_equal [ 10, 5 ], [ level(@gloves, @shop), level(tape, @van) ]
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undone. Put back 2 ea of Gloves at Shop and 1 ea of Tape at Van."
  end

  test "approval isn't got round: a waiting request is withdrawn, an approved one is the approver's to reverse" do
    @org.update!(require_adjustment_approval: true)
    member = create_user
    add_member(@org, member, "member")
    sign_in member
    offer = use!(quantity: "2")
    request = @org.adjustment_requests.sole
    assert request.pending?
    assert_equal 10, level(@gloves, @shop)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: /sent for approval/
    assert_select ".toast form[action=?]", undo_path(org)

    undo!(offer)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undone. Withdrew #{request.reference}, so it won't change stock."
    assert request.reload.cancelled?
    assert_equal 10, level(@gloves, @shop)

    offer = use!(quantity: "3")
    request = @org.adjustment_requests.pending.sole
    Inventory::AdjustmentApproval.approve!(request:, actor: @owner)
    undo!(offer)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "#{@user.name} has already approved #{request.reference}. Ask them to reverse it in Activity."
    assert_equal 7, level(@gloves, @shop)
  end

  test "someone who can no longer make the change there, or whose undo would now need approval, can't undo it" do
    member = create_user
    membership = add_member(@org, member, "member")
    sign_in member
    offer = use!
    membership.update!(role: @org.roles.find_by!(key: "viewer"))
    undo!(offer)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "You can't change stock at Shop any more, so it can't be undone."
    assert_equal 8, level(@gloves, @shop)

    membership.update!(role: @org.roles.find_by!(key: "member"))
    offer = use!(quantity: "1")
    @org.update!(require_adjustment_approval: true)
    undo!(offer)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undoing this would need approval now. Put it right on Update stock, which sends it for approval."
    assert_equal 7, level(@gloves, @shop)
  end

  test "nothing is offered for a change that didn't happen, or one sent twice" do
    post usage_path(org), params: { item_id: @gloves.id, quantity: "50", location_id: @shop.id, idempotency_key: SecureRandom.uuid }
    assert_response :unprocessable_content
    assert_nil flash[:undo]

    key = SecureRandom.uuid
    post usage_path(org), params: { item_id: @gloves.id, quantity: "1", location_id: @shop.id, idempotency_key: key }
    assert flash[:undo]
    follow_redirect!
    post usage_path(org), params: { item_id: @gloves.id, quantity: "1", location_id: @shop.id, idempotency_key: key }
    assert_nil flash[:undo], "the same form sent again offers nothing"
    assert_equal 9, level(@gloves, @shop)
    follow_redirect!

    post adjustments_path(org.merge(item_id: @gloves.id)), params: { idempotency_key: SecureRandom.uuid, location_id: @shop.id,
                                                                     adjustment: { change: "set", quantity: "9", note: "checked", expected_quantity: "9" } }
    assert_nil flash[:undo], "a set that changed nothing has nothing to undo"
  end

  test "the API returns what a reversal takes back" do
    offer = use!
    undo!(offer)
    reversal = @org.stock_transactions.find_by!(kind: "reversal")
    json = Api::V1::Serializers.transaction(reversal)
    assert_equal reversal.reversal_of_id, json[:reversal_of_id]
    assert_equal "Undone by #{@user.name}", json[:note]
  end
end
