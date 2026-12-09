require "test_helper"

# What's on order (Purchasing::OnOrder) and the one definition of low it feeds (ADR-074): stock health, What to
# reorder, the stock alerts, lead times and approvals.
class OnOrderTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[purchasing])
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van")
    @bin = create_location(@org, name: "Van bin", parent: @van)
    @vendor = @org.vendors.create!(name: "Acme Supply", lead_time_days: 5, email: "orders@acme.example")
  end

  def order(item, quantity, status: "ordered", ship_to: @shop, expected_on: nil, received: 0, per: 1)
    po = @org.purchase_orders.create!(vendor: @vendor, status:, ship_to_location: ship_to, expected_on:, created_by: @user)
    po.lines.create!(organization: @org, item:, quantity_ordered: quantity, quantity_received: received, units_per_package: per, unit_cost: 1)
    po
  end

  def item(name, on_hand, location: @shop, **attrs)
    create_item(@org, name:, vendor: @vendor, **attrs).tap { |i| stock!(i, location, on_hand, actor: @owner) if on_hand.positive? }
  end

  test "on order: open orders' outstanding quantity in stock units, the soonest first; nothing with purchase orders off" do
    gloves = item("Gloves", 2, min_quantity: 10)
    later = order(gloves, 3, status: "draft", expected_on: Date.current + 9)
    sooner = order(gloves, 4, per: 2, received: 1, expected_on: Date.current + 2) # 3 boxes of 2 still to come
    order(gloves, 50, status: "received")
    order(gloves, 50, status: "cancelled")

    on_order = Purchasing::OnOrder.new(@org)
    assert_equal({ gloves.id => 9 }, on_order.totals([ gloves.id ]))
    assert_equal [ [ sooner, 6 ], [ later, 3 ] ], on_order.entries([ gloves.id ])[gloves.id].map { |e| [ e.purchase_order, e.quantity ] }
    assert_equal [ true, false ], on_order.entries([ gloves.id ])[gloves.id].map(&:placed?), "a draft isn't on its way yet"

    @org.update!(features: @org.features - %w[purchasing])
    assert_empty Purchasing::OnOrder.new(@org).totals([ gloves.id ])
    assert_empty Purchasing::OnOrder.new(@org).entries([ gloves.id ])
  end

  test "on order at a place counts orders delivering there or somewhere inside it, not elsewhere" do
    gloves = item("Gloves", 0)
    order(gloves, 4, ship_to: @bin)
    order(gloves, 7, ship_to: @shop)
    at = Purchasing::OnOrder.new(@org).at_locations([ [ gloves.id, @van.id ], [ gloves.id, @shop.id ], [ gloves.id, @bin.id ] ])
    assert_equal({ [ gloves.id, @van.id ] => 4, [ gloves.id, @shop.id ] => 7, [ gloves.id, @bin.id ] => 4 }, at)
  end

  test "stock health: covered by open orders is On order, not low or out; out with no minimum is its own group, not at risk" do
    covered = item("Covered", 2, min_quantity: 5)
    order(covered, 4) # 2 + 4 > 5
    short = item("Short", 2, min_quantity: 5)
    order(short, 3) # 2 + 3 is still at the minimum
    out_covered = item("Out but coming", 0, min_quantity: 1)
    order(out_covered, 2, status: "draft")
    item("Out", 0, min_quantity: 1)
    item("Never stocked", 0)
    item("Healthy", 9, min_quantity: 5)
    item("No minimum", 3)
    level_covered = item("Van gloves", 1, location: @van)
    @org.reorder_levels.create!(item: level_covered, location: @van, min_quantity: 4)
    order(level_covered, 5, ship_to: @bin)
    level_elsewhere = item("Van tape", 1, location: @van)
    @org.reorder_levels.create!(item: level_elsewhere, location: @van, min_quantity: 4)
    order(level_elsewhere, 5, ship_to: @shop) # not coming to the van

    health = Items::Health.new(@org, membership: @owner)
    assert_equal({ "healthy" => 1, "low" => 2, "out" => 1, "on_order" => 3, "not_stocked" => 1, "no_min" => 1 }, health.counts)
    { "low" => [ "Short", "Van tape" ], "out" => [ "Out" ], "on_order" => [ "Covered", "Out but coming", "Van gloves" ],
      "not_stocked" => [ "Never stocked" ], "at_risk" => [ "Out", "Short", "Van tape" ] }.each do |group, names|
      assert_equal names, health.scope(group).order(:name).pluck(:name), group
    end
    assert_equal 3, health.at_risk
    assert_equal health.counts.values.sum, health.total, "every item in one group"
    groups = health.groups_for(@org.items.pluck(:id))
    assert_equal health.counts.reject { |_, n| n.zero? }, groups.values.tally.sort.to_h.slice(*health.counts.keys), "the list's badges agree with the counts"
    assert_equal "on_order", health.group_of(covered)
    assert_equal :not_stocked, Item.find_by!(name: "Never stocked").stock_state

    @org.update!(features: @org.features - %w[purchasing])
    off = Items::Health.new(@org, membership: @owner).counts
    assert_equal [ 0, 4, 2 ], off.values_at("on_order", "low", "out"), "with purchase orders off, nothing is on order"
  end

  test "health without any minimum: nothing is low, so it says so instead of a ring" do
    item("Beans", 3)
    item("Milk", 0)
    health = Items::Health.new(@org, membership: @owner)
    assert_not health.minimums?
    assert_equal 0, health.at_risk
  end

  test "what to reorder: most urgent first, each with its minimum and reason, and the low items orders cover counted" do
    nearly = item("Nearly", 8, min_quantity: 10)
    half = item("Half", 3, min_quantity: 6)
    out = item("Zulu, out", 0, min_quantity: 2)
    covered = item("Covered", 1, min_quantity: 2)
    order(covered, 5)
    partly = item("Partly", 1, min_quantity: 10)
    order(partly, 2)

    reorder = Purchasing::ReorderSuggestions.new(@org)
    assert_equal [ "Zulu, out", "Partly", "Half", "Nearly" ], reorder.call.map { |s| s.item.name }, "out first, then the furthest below its minimum for its size"
    row = reorder.call.find { |s| s.item == partly }
    assert_equal [ 10, 1, 2, 7 ], [ row.minimum, row.on_hand, row.on_order, row.suggested ]
    assert_equal 1, reorder.covered_count
    assert_equal Items::Health.new(@org, membership: @owner).counts["on_order"], reorder.covered_count
    assert [ nearly, half, out ].all? { |i| reorder.call.any? { |s| s.item == i } }
  end

  test "drafting every row makes one order per vendor however many lines, expected after the vendor's lead time" do
    other = @org.vendors.create!(name: "Bolt Barn")
    items = Array.new(120) { |i| item("Part #{i.to_s.rjust(3, '0')}", 1, min_quantity: 5) }
    item("Bolts", 0, min_quantity: 5).update!(vendor: other)
    reorder = Purchasing::ReorderSuggestions.new(@org)
    pos = reorder.create_drafts!(actor: @owner, keys: reorder.call.map(&:key))
    assert_equal [ 1, 120 ], pos.map { |po| po.lines.size }.sort
    acme = pos.find { |po| po.vendor == @vendor }
    assert_equal Date.current + 5, acme.expected_on
    assert_nil pos.find { |po| po.vendor == other }.expected_on, "no lead time, no date"
    assert_equal items.first.name, acme.lines.first.item.name
    assert_empty Purchasing::ReorderSuggestions.new(@org).call
  end

  test "marking ordered expects it after the vendor's lead time from today, or the date given, so late deliveries show" do
    gloves = item("Gloves", 0, min_quantity: 5)
    po = order(gloves, 5, status: "approved")
    Purchasing::Workflow.mark_ordered!(po:, actor: @owner)
    assert_equal [ "ordered", Date.current + 5 ], [ po.reload.status, po.expected_on ]

    later = order(gloves, 5, status: "approved", expected_on: Date.current + 30)
    Purchasing::Workflow.mark_ordered!(po: later, actor: @owner)
    assert_equal Date.current + 30, later.reload.expected_on, "a later date already set (what the vendor said) stays"

    given = order(gloves, 5, status: "approved")
    Purchasing::Workflow.mark_ordered!(po: given, actor: @owner, expected_on: Date.current + 1)
    assert_equal Date.current + 1, given.reload.expected_on
    assert_includes @org.purchase_orders.late(Date.current + 2), given
  end

  test "email to vendor: the PDF to the vendor's address only, a copy to the sender, recorded and marked ordered" do
    gloves = item("Gloves", 0, min_quantity: 5)
    po = order(gloves, 5, status: "approved")
    assert_enqueued_emails 1 do
      Purchasing::Workflow.email_to_vendor!(po:, actor: @owner)
    end
    po.reload
    assert_equal [ "ordered", "orders@acme.example", Date.current + 5 ], [ po.status, po.emailed_to, po.expected_on ]
    assert po.emailed_at
    assert AuditEvent.where(auditable: po, action: "purchase_order.ordered").exists?

    mail = PurchaseOrderMailer.with(purchase_order: po, sender: @user).to_vendor
    assert_equal [ "orders@acme.example" ], mail.to
    assert_equal [ @user.email ], mail.cc
    assert_equal [ @user.email ], mail.reply_to
    assert_nil mail.bcc
    assert_equal [ "#{po.reference}.pdf" ], mail.attachments.map(&:filename)
    assert_match "#{@org.name} via", mail[:from].display_names.first
    assert_match po.reference, mail.subject

    @vendor.update!(email: nil)
    bare = order(gloves, 5, status: "approved")
    error = assert_raises(Purchasing::Error) { Purchasing::Workflow.email_to_vendor!(po: bare, actor: @owner) }
    assert_match "Add one on the vendor's page", error.message
    assert bare.reload.approved?
    assert_nil PurchaseOrderMailer.with(purchase_order: bare, sender: @user).to_vendor.message.to, "never sent without the vendor's own address"

    draft = order(gloves, 5, status: "draft")
    @vendor.update!(email: "orders@acme.example")
    assert_raises(Purchasing::Error) { Purchasing::Workflow.email_to_vendor!(po: draft, actor: @owner) }
  end

  test "self-approval off: your own order or stock change isn't waiting for you, and Approve isn't offered" do
    @org.update!(po_approval_required: true, allow_self_approval: false)
    manager = add_member(@org, nil, "manager")
    gloves = item("Gloves", 0, min_quantity: 5)
    own = order(gloves, 5, status: "draft")
    own.update!(created_by: manager.user)
    Purchasing::Workflow.submit!(po: own, actor: manager)
    theirs = order(gloves, 5, status: "pending_approval")
    theirs.update!(submitted_by: @user)

    assert_equal [ theirs ], @org.purchase_orders.awaiting_approval_by(manager).to_a
    assert_not own.approvable_by?(manager)
    assert theirs.approvable_by?(manager)
    assert own.approvable_by?(@owner)
    needs = Dashboard::NeedsYou.new(organization: @org, membership: manager, health: Items::Health.new(@org, membership: manager), routes: Rails.application.routes.url_helpers)
    assert_match "1 purchase order waiting", needs.rows.find { |r| r.key == "order_approvals" }&.title.to_s

    @org.update!(allow_self_approval: true)
    assert_equal 2, @org.purchase_orders.awaiting_approval_by(manager.reload).count
    assert own.reload.approvable_by?(manager)
  end

  test "stock alerts: none raised or kept for stock open orders cover, nor for out of stock with no minimum" do
    bolts = item("Bolts", 1, min_quantity: 5)
    Alerts::Evaluator.check_stock(@org, [ bolts.id ])
    assert @org.alerts.open.exists?(dedupe_key: "low_stock:#{bolts.id}")

    po = order(bolts, 10)
    Alerts::Evaluator.check_stock(@org, [ bolts.id ])
    assert_not @org.alerts.open.exists?(dedupe_key: "low_stock:#{bolts.id}"), "1 + 10 on order is above 5"

    Purchasing::Workflow.cancel!(po:, actor: @owner)
    perform_enqueued_jobs only: StockAlertsJob
    assert @org.alerts.open.exists?(dedupe_key: "low_stock:#{bolts.id}"), "a cancelled order brings it back"

    van_level = item("Van bolts", 0, location: @van)
    @org.reorder_levels.create!(item: van_level, location: @van, min_quantity: 2)
    order(van_level, 5, ship_to: @van)
    Alerts::Evaluator.check_stock(@org, [ van_level.id ])
    assert_not @org.alerts.open.where("dedupe_key LIKE ?", "%#{van_level.id}%").exists?, "the van's minimum is covered by an order to the van"

    unstocked = item("Unstocked", 0)
    @org.alerts.create!(kind: "out_of_stock", dedupe_key: "out_of_stock:#{unstocked.id}", subject: unstocked, title: "x", severity: "critical", status: "open", triggered_at: Time.current)
    Alerts::Evaluator.daily(@org)
    assert_not @org.alerts.open.exists?(dedupe_key: "out_of_stock:#{unstocked.id}"), "no minimum: out, not stocked, not an alert"
  end
end
