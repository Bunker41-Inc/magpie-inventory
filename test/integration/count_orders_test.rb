require "test_helper"

# From a finished count to an order (ADR-028): what to order, draft orders by
# vendor that remember the count, receiving, and short deliveries.
class CountOrdersTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[purchasing])
    @shop = create_location(@org, name: "Shop")
    @bin = create_location(@org, name: "Bin 4", parent: @shop, kind: "bin")
    @van = create_location(@org, name: "Van")
    @supply = @org.vendors.create!(name: "Supply Co")
    @tools = @org.vendors.create!(name: "Tool Depot")
    @gloves = create_item(@org, name: "Gloves", vendor: @supply, cost: "2", min_quantity: 10)
    @tape = create_item(@org, name: "Tape", vendor: @tools)
    @glue = create_item(@org, name: "Glue")
    @spare = create_item(@org, name: "Not counted", vendor: @supply, min_quantity: 100)
    stock!(@gloves, @bin, 8, actor: @owner)
    stock!(@tape, @bin, 3, actor: @owner)
    stock!(@glue, @bin, 1, actor: @owner)
    stock!(@spare, @van, 1, actor: @owner)
    @org.reorder_levels.create!(item: @tape, location: @shop, min_quantity: 5, reorder_quantity: 12)
    @org.reorder_levels.create!(item: @glue, location: @shop, min_quantity: 2)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def complete_count(location:, counted:)
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "locations", location_ids: [ location.id ], name: "Shop count")
    assert form.save, form.errors.full_messages.to_sentence
    count = form.count
    counted.each do |item, quantity|
      line = count.lines.find_by!(item:)
      Counts::RecordEntry.call(count:, actor: @owner, client_uuid: SecureRandom.uuid, line:, quantity: quantity.to_s, mode: "set")
    end
    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Analysis.for(count.reload).unresolved.each { |row| Counts::Workflow.resolve!(count:, actor: @owner, line: row.line, resolution: "adjust", note: "Counted") }
    Counts::Complete.call(count: count.reload, actor: @owner)
    count.reload
  end

  test "count, see what to order by vendor, make the drafts, receive one short and close it" do
    count = complete_count(location: @shop, counted: { @gloves => 6, @tape => 3, @glue => 1 })
    get review_stock_count_path(count, **org)
    assert_select "#count-order a[href=?]", stock_count_order_path(count, **org)

    get stock_count_order_path(count, **org)
    assert_response :success
    assert_select "section h2", text: "Supply Co"
    assert_select "section h2", text: "Tool Depot"
    assert_select "section h2", text: "No vendor yet"
    # To order comes right after the item (in view on a phone), then counted, minimum and on order.
    assert_select "tr", text: /Gloves\s+All locations\s+4 ea\s+6\s+10\s+0/m
    assert_select "tr", text: /Tape\s+Shop\s+12 ea\s+3\s+5\s+0/m
    assert_select "tr", text: /Glue.*Set a vendor/m
    assert_select "input[disabled][id=?]", "order_#{@glue.id}-#{@shop.id}"
    assert_select "tr", text: /Not counted/, count: 0, message: "only what the count covered"

    post stock_count_order_path(count, **org), params: { keys: [ "#{@gloves.id}-", "#{@tape.id}-#{@shop.id}", "#{@spare.id}-" ] }
    assert_redirected_to stock_count_order_path(count, **org)
    assert_equal "2 draft orders created, one for each vendor.", flash[:notice]
    orders = @org.purchase_orders.joins(:vendor).order("vendors.name").to_a
    assert_equal [ [ "Supply Co", [ "Gloves" ], count.id ], [ "Tool Depot", [ "Tape" ], count.id ] ], orders.map { |po| [ po.vendor.name, po.lines.map { |l| l.item.name }, po.stock_count_id ] },
                 "the uncounted item isn't ordered from here"
    follow_redirect!
    assert_select "#count-orders-heading", "Orders from this count"
    get review_stock_count_path(count, **org)
    assert_select "#count-order", text: /PO-\d+ \(draft\)/

    po = orders.last
    get purchase_order_path(po, **org)
    assert_select "aside a", text: "#{count.reference} Shop count"
    Purchasing::Workflow.submit!(po:, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po: po.reload, actor: @owner)
    line = po.lines.sole
    post purchase_order_receipts_path(po, **org), params: { location_id: @bin.id, quantities: { line.id => "8" }, close_short: "1", idempotency_key: "r1" }
    assert_redirected_to purchase_order_path(po, **org)
    assert_match "recorded as short", flash[:notice]
    assert_equal [ "closed", 8, 4 ], [ po.reload.status, line.reload.quantity_received, line.quantity_short ]
    assert_equal({ "short" => { @tape.id.to_s => "4" } }, @org.audit_events.where(action: "purchase_order.closed").last.data)

    follow_redirect!
    assert_select "#po-short", text: /Tape \(4 didn't arrive\)/
    assert_select "th", text: "Short"

    # 3 + 8 = 11 is above the minimum of 5: nothing more to order for the tape.
    assert_empty Purchasing::ReorderSuggestions.new(@org, membership: @owner).call.select { |s| s.item == @tape }
    get report_path("purchase_orders", **org)
    assert_select "td", text: "1"
  end

  test "moves first, then the rest; the count has to be finished; people who can't buy can't see it" do
    stock!(@tape, @van, 20, actor: @owner)
    count = complete_count(location: @shop, counted: { @gloves => 8, @tape => 3, @glue => 1 })
    get stock_count_order_path(count, **org)
    assert_select "#move-suggestions tr", text: /Tape\s+\S+ ea\s+Van\s+Shop/m
    assert_select "#move-suggestions input[name=return_to][value=?]", "count-#{count.id}"
    assert_select "tr", text: /Tape/, count: 1, message: "only the move: the van covers it"
    post suggested_transfers_path(org), params: { moves: [ "#{@tape.id}-#{@van.id}-#{@shop.id}-" ], idempotency_key: "m1", return_to: "count-#{count.id}" }
    assert_redirected_to stock_count_order_path(count, **org)
    get stock_count_order_path(count, moves: "off", **org)
    assert_select "tr", text: /Tape/, count: 0, message: "moved, so nothing to buy"

    draft = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", name: "Open").tap(&:save).count
    get stock_count_order_path(draft, **org)
    assert_redirected_to review_stock_count_path(draft, **org)

    member = add_member(@org, nil, "member")
    sign_in member.user
    get stock_count_order_path(count, **org)
    assert_response :forbidden
    get review_stock_count_path(count, **org)
    assert_select "#count-order", 0
  end
end
