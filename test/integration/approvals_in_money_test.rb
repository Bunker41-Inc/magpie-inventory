require "test_helper"

# Approval limits in money as well as units, and what the approver sees before deciding (ADR-079).
class ApprovalsInMoneyTest < ActionDispatch::IntegrationTest
  setup do
    @org, @owner_user, @owner = setup_org
    @org.update!(require_adjustment_approval: true)
    @shelf = create_location(@org, name: "Shelf")
    @gloves = create_item(@org, name: "Gloves", cost: "10.00")
    stock!(@gloves, @shelf, 20, actor: @owner)
    @member = add_member(@org, nil, "member")
    @manager = add_member(@org, nil, "manager")
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def waits?(quantity, item = @gloves)
    Inventory::AdjustmentApproval.required?(organization: @org, actor: @member, location: @shelf, quantity_change: -quantity.to_d, item:)
  end

  def ask(quantity, item: @gloves, user: @member.user)
    sign_in user
    post adjustments_path(**org, item_id: item.id, location_id: @shelf.id),
         params: { idempotency_key: SecureRandom.uuid, adjustment: { change: "remove", quantity: quantity.to_s, reason: "damage" } }
    @org.adjustment_requests.order(:id).last
  end

  test "a money limit lets changes worth less through and holds the rest" do
    @org.update!(adjustment_approval_value_threshold: 50)
    assert_not waits?(5), "5 × $10 = $50 isn't over $50"
    assert waits?(6)
    assert_not Inventory::AdjustmentApproval.required?(organization: @org, actor: @manager, location: @shelf, quantity_change: -6, item: @gloves), "approvers' own changes apply"
  end

  test "with both limits a change waits when it's over either" do
    @org.update!(adjustment_approval_threshold: 10, adjustment_approval_value_threshold: 50)
    assert_not waits?(4)
    assert waits?(6), "over the money limit, within the units"
    cheap = create_item(@org, name: "Washers", cost: "0.10")
    assert waits?(11, cheap), "over the units, within the money"
  end

  test "an item with no cost waits under a money limit alone, and units decide when there's a units limit too" do
    free = create_item(@org, name: "Rags")
    @org.update!(adjustment_approval_value_threshold: 50)
    assert waits?(1, free)
    @org.update!(adjustment_approval_threshold: 10)
    assert_not waits?(1, free)
    assert waits?(11, free)
  end

  test "Undo still refuses when putting it back would be over the money limit" do
    @org.update!(require_adjustment_approval: false)
    sign_in @member.user
    post usage_path(org), params: { item_id: @gloves.id, quantity: "6", location_id: @shelf.id, idempotency_key: SecureRandom.uuid }
    offer = flash[:undo]
    assert_equal 14, level(@gloves, @shelf)
    @org.update!(require_adjustment_approval: true, adjustment_approval_value_threshold: 50)
    post undo_path(org), params: { token: offer["token"], return_to: "/o/#{@org.slug}/use" }
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undoing this would need approval now. Put it right on Update stock, which sends it for approval."
    assert_equal 14, level(@gloves, @shelf)
  end

  test "the form says the rule in money" do
    @org.update!(adjustment_approval_threshold: 10, adjustment_approval_value_threshold: 200)
    sign_in @member.user
    get new_adjustment_path(**org, item_id: @gloves.id, location_id: @shelf.id)
    assert_match "Changes of more than 10 units or worth more than $200.00 here need approval before stock changes.", response.body
  end

  test "Settings explain both limits, and that a purchase order's limit is its total" do
    @org.update!(currency: "CAD")
    sign_in @owner_user
    get settings_organization_path(org)
    assert_select "label[for=organization_adjustment_approval_value_threshold]", text: "Or worth more than (CAD)"
    assert_select "#adjustment-approval-rule", text: /quantity times the item's cost/
    assert_select "label[for=organization_po_approval_threshold]", text: "Only orders totalling at least (CAD)"
    patch settings_organization_path(org), params: { organization: { adjustment_approval_value_threshold: "250" } }
    assert_equal BigDecimal("250"), @org.reload.adjustment_approval_value_threshold
  end

  test "quiet hours are chosen in settings, off to start with, and only hours of the day" do
    sign_in @owner_user
    get settings_organization_path(org)
    assert_select "input[type=checkbox][name='organization[alert_quiet_hours]']:not([checked])"
    assert_select "select[name='organization[alert_quiet_from]'] option[selected][value='21']", text: "9 pm"
    assert_select "select[name='organization[alert_quiet_until]'] option[selected][value='7']", text: "7 am"
    patch settings_organization_path(org), params: { organization: { alert_quiet_hours: "1", alert_quiet_from: "22", alert_quiet_until: "6" } }
    assert_equal [ true, 22, 6 ], @org.reload.then { [ _1.alert_quiet_hours, _1.alert_quiet_from, _1.alert_quiet_until ] }
    patch settings_organization_path(org), params: { organization: { alert_quiet_from: "24" } }
    assert_equal 22, @org.reload.alert_quiet_from
  end

  test "the approver sees who asked, what it's worth and why it waits, the last count, recent changes and the track record" do
    @org.update!(adjustment_approval_value_threshold: 50)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", start_now: "1").tap(&:save).count
    line = count.lines.find_by!(item: @gloves)
    Counts::RecordEntry.call(count:, actor: @owner, client_uuid: SecureRandom.uuid, line:, quantity: "18", mode: "set")
    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Workflow.resolve!(count:, actor: @owner, line:, resolution: "adjust", note: "Two used")
    Counts::Complete.call(count: count.reload, actor: @owner, uncounted_policy: "keep")

    earlier = ask(7)
    Inventory::AdjustmentApproval.approve!(request: earlier, actor: @manager, note: nil)
    req = ask(6)
    assert req.pending?

    sign_in @manager.user
    get adjustment_request_path(req, **org)
    assert_select "#approval-context-card" do
      assert_select "dd", text: /#{@member.user.name} · Member/
      assert_select "#approval-value", text: /\$60\.00\s+at \$10\.00 each/
      assert_select "dd", text: "It's worth more than $50.00."
      assert_select "#approval-last-count", text: /18 ea counted, −2 ea off.*#{count.reference}/m
      assert_select "#approval-track-record", text: "Of the last 1 request: 1 approved."
      assert_select "#approval-recent-changes li", minimum: 2
    end
  end

  test "an approver who can't see costs isn't shown them" do
    @org.update!(adjustment_approval_value_threshold: 50)
    req = ask(6)
    role = @org.roles.create!(name: "Supervisor", permissions: %w[stock.approve_adjustments])
    supervisor = create_user
    @org.memberships.create!(user: supervisor, role:)
    sign_in supervisor
    get adjustment_request_path(req, **org)
    assert_select "#approval-context-card"
    assert_select "#approval-value", count: 0
    assert_no_match "$60.00", response.body
    assert_no_match "$50.00", response.body
  end
end
