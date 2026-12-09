require "test_helper"

# Knowing what's low and getting it ordered (ADR-074): what's on order shows where stock does, What to reorder sums it
# up and drafts it all, an approved order goes to the vendor by email, and Approve isn't offered on your own order.
class ReorderOnOrderTest < ActionDispatch::IntegrationTest
  def org = { script_name: "/o/#{@org.slug}" }

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[purchasing])
    @shop = create_location(@org, name: "Shop")
    @vendor = @org.vendors.create!(name: "Acme Supply", lead_time_days: 5, email: "orders@acme.example")
    sign_in @user
  end

  def item(name, on_hand, **attrs)
    create_item(@org, name:, vendor: @vendor, **attrs).tap { |i| stock!(i, @shop, on_hand, actor: @owner) if on_hand.positive? }
  end

  def order(item, quantity, status: "ordered", expected_on: Date.current + 6)
    po = @org.purchase_orders.create!(vendor: @vendor, status:, ship_to_location: @shop, expected_on:, created_by: @user)
    po.lines.create!(organization: @org, item:, quantity_ordered: quantity, unit_cost: 2)
    po
  end

  test "what's on order shows on the item, in the list and on Home, and covered stock is On the way, not red" do
    gloves = item("Gloves", 2, min_quantity: 5)
    po = order(gloves, 12)
    tape = item("Tape", 1, min_quantity: 5)
    draft = order(tape, 10, status: "draft")
    item("Bolts", 1, min_quantity: 5)

    get item_path(gloves, **org)
    assert_select "ul[aria-label='On order'] li", text: /12 ea on order · #{po.reference} · due/
    assert_select "ul[aria-label='On order'] a[href=?]", purchase_order_path(po, **org)
    assert_select ".badge-info", text: "On the way"
    assert_select ".badge-warning", text: "Low", count: 0

    get items_path(**org)
    assert_select ".badge-info", text: "On the way"
    assert_select ".badge-info", text: "On order", minimum: 1 # the draft for tape isn't on its way yet
    assert_match "10 ea on order · #{draft.reference} · draft, not sent yet", response.body

    get items_path(stock: "at_risk", **org)
    assert_select "a", text: "Bolts"
    assert_select "a", text: "Gloves", count: 0

    get dashboard_path(org)
    assert_select "#stock-health-sum", text: "1 of 3 low or out · 2 on order"
    assert_select "a[href=?]", items_path(stock: "at_risk", **org), text: /1 low\s*At or below a minimum, even with what's on order · 2 more already on order/
    assert_select "a[href=?]", purchase_orders_path(status: "draft", **org), text: /1 purchase order not sent yet/
  end

  test "out of stock with no minimum is Out, not stocked, and not counted as at risk" do
    item("Seasonal mugs", 0)
    get items_path(**org)
    assert_select ".badge-neutral", text: "Out, not stocked"
    get items_path(stock: "not_stocked", **org)
    assert_select "a", text: "Seasonal mugs"
    get items_path(stock: "at_risk", **org)
    assert_select "a", text: "Seasonal mugs", count: 0
  end

  test "what to reorder: totals at the top, minimum and reason per row, and drafting all of it across pages, one per vendor" do
    105.times { |i| item("Part #{i.to_s.rjust(3, '0')}", 1, min_quantity: 4, cost: 2) }
    covered = item("Covered", 1, min_quantity: 4)
    order(covered, 10)
    partly = item("Aardvark wire", 0, min_quantity: 9)
    order(partly, 3)

    get reorder_suggestions_path(**org)
    assert_select "#reorder-count", text: /106 rows to order, most urgent first.*1 low item is already on order, so it isn't listed/m
    assert_select "#reorder-total", text: /Order total\s*\$630\.00/ # 105 parts × 3 × $2; the wire has no cost
    assert_match "1 row with no cost not counted", response.body
    assert_select "th", text: "Minimum"
    assert_select "tbody tr", 100
    assert_select "tbody tr:first-child td.pinned", text: /Aardvark wire.*Out.*min 9 · have 0 · 3 on order/m
    assert_select "button", text: "Draft orders for all 106 rows"

    post reorder_suggestions_path(**org), params: { all: "1" }
    po = @org.purchase_orders.order(:id).last
    assert_redirected_to purchase_order_path(po, **org)
    assert_equal [ 1, 106, Date.current + 5 ], [ @org.purchase_orders.where(status: "draft").count, po.lines.count, po.expected_on ]
  end

  test "an approved order: email it to the vendor with the expected date, or mark it ordered; without an email, how to add one" do
    gloves = item("Gloves", 0, min_quantity: 5)
    po = order(gloves, 5, status: "approved", expected_on: nil)
    get purchase_order_path(po, **org)
    assert_select "#send-order", "Ready to send"
    assert_select "input[name=expected_on][value=?]", (Date.current + 5).iso8601
    assert_select "button[formaction=?]", email_purchase_order_path(po, **org), text: /Email to vendor/
    assert_match "sends the PDF to", response.body

    assert_enqueued_emails 1 do
      post email_purchase_order_path(po, **org), params: { expected_on: (Date.current + 8).iso8601, to: "someone@else.example" }
    end
    assert_redirected_to purchase_order_path(po, **org)
    assert_equal "Emailed to orders@acme.example, with a copy to you. Marked as ordered.", flash[:notice]
    assert_equal [ "ordered", Date.current + 8, "orders@acme.example" ], po.reload.values_at(:status, :expected_on, :emailed_to)
    perform_enqueued_jobs
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ "orders@acme.example" ], mail.to, "only the address on the vendor's record"
    assert_equal [ @user.email ], mail.cc
    get purchase_order_path(po, **org)
    assert_match "Emailed to:", response.body

    @vendor.update!(email: nil)
    bare = order(gloves, 5, status: "approved", expected_on: nil)
    get purchase_order_path(bare, **org)
    assert_select "button", text: /Email to vendor/, count: 0
    assert_select "a[href=?]", edit_settings_vendor_path(@vendor, **org), text: /add an email address for Acme Supply/
    post email_purchase_order_path(bare, **org)
    assert bare.reload.approved?
    post mark_ordered_purchase_order_path(bare, **org), params: { expected_on: "" }
    assert_equal [ "ordered", Date.current + 5 ], bare.reload.values_at(:status, :expected_on)
  end

  test "a new order expects delivery after the vendor's lead time unless a date is given" do
    gloves = item("Gloves", 0)
    get new_purchase_order_path(vendor_id: @vendor.id, **org)
    assert_select "input[name='purchase_order[expected_on]'][value=?]", (Date.current + 5).iso8601
    post purchase_orders_path(**org), params: { purchase_order: { vendor_id: @vendor.id, ship_to_location_id: @shop.id, expected_on: "",
                                                                  lines_attributes: { "0" => { item_id: gloves.id, quantity_ordered: "3", unit_cost: "1" } } } }
    assert_equal Date.current + 5, @org.purchase_orders.order(:id).last.expected_on
  end

  test "self-approval off: no Approve on your own order, it isn't counted as waiting for you, and it says who it's waiting for" do
    @org.update!(po_approval_required: true, allow_self_approval: false)
    gloves = item("Gloves", 0, min_quantity: 5)
    own = order(gloves, 5, status: "draft")
    Purchasing::Workflow.submit!(po: own, actor: @owner)
    assert own.reload.pending_approval?

    get purchase_order_path(own, **org)
    assert_select "button", text: "Approve", count: 0
    assert_match "Waiting for someone else to approve", response.body
    get purchase_orders_path(**org)
    assert_no_match "waiting for your approval", response.body
    assert_match "1 order you submitted is waiting for someone else to approve", response.body
    get dashboard_path(org)
    assert_no_match "waiting for approval", response.body

    other = add_member(@org, nil, "manager")
    theirs = order(gloves, 5, status: "draft")
    Purchasing::Workflow.submit!(po: theirs, actor: other)
    get purchase_order_path(theirs, **org)
    assert_select "button", text: "Approve"
    get purchase_orders_path(**org)
    assert_match "1 order waiting for your approval", response.body
  end

  test "the low and out of stock report says what's on order for each row and how the rows add up" do
    gloves = item("Gloves", 2, min_quantity: 5)
    po = order(gloves, 12)
    item("Bolts", 0, min_quantity: 5)
    get report_path("low_stock", **org)
    assert_select "th", text: "On order"
    assert_select "a[href=?]", purchase_order_path(po, **org), text: /#{po.reference} · due/
    assert_select "#report-explanation", text: /2 items at or below a minimum.*1 row is already on order/m
    assert_match "On order", response.body
  end

  test "Needs attention says what its number counts" do
    bolts = item("Bolts", 1, min_quantity: 5)
    Alerts::Evaluator.check_stock(@org, [ bolts.id ])
    get notifications_path(tab: "attention", **org)
    assert_select "#attention-breakdown", text: /1 low or out of stock \(one for each item.*not counting what's already on order\)/
  end
end
