require "test_helper"

class StockFlowTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @a = create_location(@org, name: "Location A")
    @b = create_location(@org, name: "Location B")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "adding an item with starting stock records it in the ledger" do
    post items_path(org), params: { idempotency_key: "k1", item: { name: "Hex bolts", min_quantity: "10" }, initial_quantity: "25", location_id: @a.id, barcode: "0012345678905" }
    item = @org.items.find_by!(name: "Hex bolts")
    assert_redirected_to item_path(item, **org)
    assert_equal 25, item.reload.quantity_on_hand
    assert_equal "00012345678905", item.item_barcodes.sole.lookup_value
    assert_equal "initial", item.stock_movements.sole.reason

    get item_path(item, **org)
    assert_response :success
    assert_select "h1", "Hex bolts"
  end

  test "a failed starting-stock post does not create the item" do
    viewer_user = create_user
    add_member(@org, viewer_user, "member", locations: [ @b ])
    sign_in viewer_user
    post items_path(org), params: { idempotency_key: "k2", item: { name: "Ghost item" }, initial_quantity: "5", location_id: @a.id }
    assert_response :unprocessable_content
    assert_not @org.items.exists?(name: "Ghost item")
  end

  test "scenario B: moving 5 of 25 from A to B" do
    item = create_item(@org, name: "Pipe")
    stock!(item, @a, 25, actor: @owner)
    stock!(item, @b, 10, actor: @owner)

    post transfers_path(org.merge(item_id: item.id)), params: { idempotency_key: "move-1", from_location_id: @a.id, to_location_id: @b.id, transfer: { quantity: "5", note: "restock van" } }
    assert_redirected_to new_transfer_path(**org), "back to choosing the next item to move"
    assert_equal 20, level(item, @a)
    assert_equal 15, level(item, @b)

    txn = @org.stock_transactions.find_by!(kind: "transfer")
    assert_equal @user, txn.user
    assert_equal %w[transfer_out transfer_in], txn.stock_movements.map(&:reason)
    get stock_transaction_path(txn, **org)
    assert_response :success
  end

  test "double-submitting the same form applies stock once" do
    item = create_item(@org)
    2.times do
      post adjustments_path(org.merge(item_id: item.id)), params: { idempotency_key: "same", location_id: @a.id, adjustment: { change: "add", quantity: "4", reason: "receipt" } }
    end
    assert_equal 4, level(item, @a)
    assert_equal 1, @org.stock_transactions.count
  end

  test "setting a quantity that changed meanwhile asks for confirmation" do
    item = create_item(@org)
    stock!(item, @a, 10, actor: @owner)
    post adjustments_path(org.merge(item_id: item.id)), params: { idempotency_key: "set-1", location_id: @a.id, adjustment: { change: "set", quantity: "8", expected_quantity: "6", note: "recount" } }
    assert_response :unprocessable_content
    assert_match(/changed to 10/, response.body)
    assert_equal 10, level(item, @a)
  end

  test "removing more than is available shows an error" do
    item = create_item(@org)
    stock!(item, @a, 2, actor: @owner)
    post adjustments_path(org.merge(item_id: item.id)), params: { idempotency_key: "r1", location_id: @a.id, adjustment: { change: "remove", quantity: "5", reason: "usage" } }
    assert_response :unprocessable_content
    assert_match(/Not enough/, response.body)
  end

  test "reversing a change" do
    item = create_item(@org)
    result = stock!(item, @a, 9, actor: @owner)
    post reverse_stock_transaction_path(result.stock_transaction, **org), params: { note: "entered twice" }
    assert_equal 0, level(item, @a)
    post reverse_stock_transaction_path(result.stock_transaction, **org), params: { note: "again" }
    assert_equal 0, level(item, @a)
  end

  test "core pages render" do
    item = create_item(@org, name: "Tape")
    stock!(item, @a, 3, actor: @owner)
    [ dashboard_path(org), items_path(org), items_path(org.merge(view: "grid")), items_path(org.merge(q: "tap")), new_item_path(org),
      edit_item_path(item, **org), history_item_path(item, **org), locations_path(org), location_path(@a, **org), new_location_path(org),
      new_category_path(org), new_adjustment_path(org), new_adjustment_path(org.merge(item_id: item.id)), new_transfer_path(org.merge(item_id: item.id)),
      stock_transactions_path(org), search_path(org.merge(q: "tape")), scan_path(org), archived_items_path(org),
      settings_organization_path(org), settings_members_path(org), settings_roles_path(org), settings_custom_fields_path(org),
      settings_units_path(org), settings_tags_path(org), settings_vendors_path(org),
      new_settings_invitation_path(org), account_path, security_account_path, help_path ].each do |path|
      get path
      assert_response :success, "GET #{path} → #{response.status}"
    end
  end

  test "scan endpoint resolves items and never auto-creates for unknown codes" do
    item = create_item(@org, name: "Scanned thing")
    item.item_barcodes.create!(organization: @org, value: "012345678905")
    post scan_path(org.merge(format: :json)), params: { code: "0012345678905", mode: "adjust" }
    body = response.parsed_body
    assert_equal "found", body["status"]
    assert_equal new_adjustment_path(org.merge(item_id: item.id)), body["next_url"]

    post scan_path(org.merge(format: :json)), params: { code: "NOPE-123", mode: "lookup" }
    assert_equal "unknown", response.parsed_body["status"]
    assert_equal new_item_path(org.merge(barcode: "NOPE-123")), response.parsed_body["next_url"]
    assert_equal 0, StockMovement.count
  end
end
