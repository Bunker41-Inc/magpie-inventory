require "test_helper"

# Putting a delivery away (Purchasing::PutAway): received into Receiving, each line is offered a one-tap move to its
# usual place, all at once or line by line, and the receipt's toast says how much of the order is in.
class PutAwayTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org(features: %w[purchasing lots])
    @stores = create_location(@org, name: "Stores")
    @receiving = create_location(@org, name: "Receiving", parent: @stores)
    @aisle = create_location(@org, name: "Aisle 12", parent: @stores)
    @shelf_b = create_location(@org, name: "Shelf B", parent: @aisle)
    @shelf_c = create_location(@org, name: "Shelf C", parent: @aisle)
    @vendor = @org.vendors.create!(name: "Ridgeway Truck & Brake")
    @pump = create_item(@org, name: "Brake cooling pump", vendor: @vendor)
    @valve = create_item(@org, name: "Treadle valve", vendor: @vendor)
    @new_part = create_item(@org, name: "Slack adjuster", vendor: @vendor)
    stock!(@pump, @shelf_b, 3, actor: @owner)
    stock!(@pump, @shelf_c, 1, actor: @owner)
    # The valve's shelf is empty, but it was put away on Shelf C last time.
    stock!(@valve, @receiving, 2, actor: @owner)
    post_stock(@org, @owner, [ ledger_line(@valve, @receiving, -2, "transfer_out"), ledger_line(@valve, @shelf_c, 2, "transfer_in") ], kind: "transfer")
    stock!(@valve, @shelf_c, -2, actor: @owner)
    @po = @org.purchase_orders.create!(vendor: @vendor, status: "ordered", ship_to_location: @receiving, created_by: @user)
    [ @pump, @valve, @new_part ].each { |item| @po.lines.create!(organization: @org, item:, quantity_ordered: 2, unit_cost: 10) }
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }
  def po_line(item) = @po.lines.find_by!(item:)

  def receive(quantities)
    post purchase_order_receipts_path(@po, **org), params: { location_id: @receiving.id, idempotency_key: SecureRandom.uuid,
                                                             quantities: quantities.transform_keys { |item| po_line(item).id } }
    assert_redirected_to purchase_order_path(@po, **org)
    follow_redirect!
  end

  def receipt_line(item) = ReceiptLine.joins(:purchase_order_line).where(purchase_order_lines: { item_id: item.id }).last

  test "the receipt says how much of the order is in, and offers each line its usual place" do
    receive(@pump => "2", @valve => "1")
    assert_select ".toast [data-toast-message]", text: "Received into Receiving: 1 of 3 lines in."
    assert_select "#put-away" do
      assert_select "h2", "Put it away"
      assert_select "p", text: /2 lines still in Receiving/
      assert_select "select[name='to[#{receipt_line(@pump).id}]'] option[selected]", text: "Stores › Aisle 12 › Shelf B", message: "where most of it is"
      assert_select "select[name='to[#{receipt_line(@valve).id}]'] option[selected]", text: "Stores › Aisle 12 › Shelf C", message: "where it went last time"
      assert_select "button[name=line][value='#{receipt_line(@pump).id}']", "Move"
      assert_select "button", text: "Put all away"
    end

    post purchase_order_put_away_path(@po, **org), params: { idempotency_key: SecureRandom.uuid, line: receipt_line(@pump).id,
                                                            to: { receipt_line(@pump).id => @shelf_b.id, receipt_line(@valve).id => @shelf_c.id } }
    assert_redirected_to purchase_order_path(@po, **org)
    assert flash[:undo], "a put-away can be undone"
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Put away 2 ea of Brake cooling pump on Shelf B."
    assert_equal [ 0, 5 ], [ level(@pump, @receiving), level(@pump, @shelf_b) ]
    assert_equal 1, level(@valve, @receiving), "only the line chosen"
    assert_select "#put-away select[name='to[#{receipt_line(@pump).id}]']", count: 0
    assert_select "#put-away select[name='to[#{receipt_line(@valve).id}]']"
    txn = @org.stock_transactions.where(kind: "transfer").last
    assert_equal [ "Receipt", "Put away #{@po.reference}" ], [ txn.source_type, txn.note ]

    post purchase_order_put_away_path(@po, **org), params: { idempotency_key: SecureRandom.uuid }
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Put away 1 ea of Treadle valve on Shelf C."
    assert_equal [ 0, 1 ], [ level(@valve, @receiving), level(@valve, @shelf_c) ]
    assert_select "#put-away", count: 0, message: "nothing left to put away"
  end

  test "all at once moves every line with somewhere to go; a line with no usual place waits to be given one" do
    receive(@pump => "2", @valve => "2", @new_part => "2")
    assert_select ".toast [data-toast-message]", text: "Received into Receiving: all 3 lines in."
    assert_select "select[name='to[#{receipt_line(@new_part).id}]'] option[value='']", text: "Choose a place"

    post purchase_order_put_away_path(@po, **org), params: { idempotency_key: SecureRandom.uuid }
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Put away 2 lines from Receiving."
    assert_equal [ 0, 0, 2 ], [ level(@pump, @receiving), level(@valve, @receiving), level(@new_part, @receiving) ]
    assert_select "#put-away select[name='to[#{receipt_line(@new_part).id}]']"

    post purchase_order_put_away_path(@po, **org), params: { idempotency_key: SecureRandom.uuid, line: receipt_line(@new_part).id,
                                                            to: { receipt_line(@new_part).id => @shelf_c.id } }
    assert_equal [ 0, 2 ], [ level(@new_part, @receiving), level(@new_part, @shelf_c) ]
  end

  test "an undone put-away is offered again; nothing is offered without a usual place or the right to move stock" do
    receive(@pump => "2")
    post purchase_order_put_away_path(@po, **org), params: { idempotency_key: SecureRandom.uuid, line: receipt_line(@pump).id }
    post undo_path(org), params: { token: flash[:undo]["token"], return_to: "/o/#{@org.slug}/purchase_orders/#{@po.id}" }
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Undone. Moved 2 ea of Brake cooling pump back to Receiving."
    assert_select "#put-away select[name='to[#{receipt_line(@pump).id}]']"

    clerk = create_user
    add_member(@org, clerk, "viewer")
    sign_in clerk
    get purchase_order_path(@po, **org)
    assert_select "#put-away", count: 0

    sign_in @user
    other = @org.purchase_orders.create!(vendor: @vendor, status: "ordered", ship_to_location: @receiving, created_by: @user)
    line = other.lines.create!(organization: @org, item: create_item(@org, name: "Brand new part"), quantity_ordered: 1, unit_cost: 5)
    post purchase_order_receipts_path(other, **org), params: { location_id: @receiving.id, idempotency_key: SecureRandom.uuid, quantities: { line.id => "1" } }
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Received into Receiving: the order's all in."
    assert_select "#put-away", count: 0, message: "no line has a usual place: nothing to offer"
  end

  test "a lot-tracked line is put away in its lot" do
    oil = create_item(@org, name: "Hydraulic oil", vendor: @vendor, track_lots: true)
    lot = oil.lots.create!(organization: @org, number: "OLD")
    post_stock(@org, @owner, ledger_line(oil, @shelf_b, 1, "initial", lot:))
    line = @po.lines.create!(organization: @org, item: oil, quantity_ordered: 2, unit_cost: 10)
    post purchase_order_receipts_path(@po, **org), params: { location_id: @receiving.id, idempotency_key: SecureRandom.uuid,
                                                             quantities: { line.id => "2" }, lots: { line.id => "NEW" } }
    follow_redirect!
    post purchase_order_put_away_path(@po, **org), params: { idempotency_key: SecureRandom.uuid, line: receipt_line(oil).id }
    new_lot = oil.lots.find_by!(number: "NEW")
    assert_equal [ 0, 2 ], [ level(oil, @receiving, lot: new_lot), level(oil, @shelf_b, lot: new_lot) ]
  end
end
