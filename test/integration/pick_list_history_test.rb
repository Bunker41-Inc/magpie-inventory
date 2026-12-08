require "test_helper"

# Pick lists were removed (ADR-071), but the ledger is append-only: stock a pick list took off stays in the history,
# as a "pick" transaction whose source, a PickList, no longer exists. It still reads everywhere history shows.
class PickListHistoryTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @gloves = create_item(@org, name: "Gloves", cost: "2")
    stock!(@gloves, @shop, 10, actor: @owner)
    @pick = old_pick!(@org, @user, @gloves, @shop, 3, list_id: 12, note: "PL-00012 · Van order", job_reference: "WO-1180")
    AuditEvent.create!(organization: @org, user: @user, action: "pick_list.completed", auditable_type: "PickList", auditable_id: 12)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "the stock change reads without its pick list" do
    assert_nil @pick.reload.source
    assert_equal "Picked", @pick.kind_label
    assert_equal [ "Picked" ], @pick.stock_movements.map(&:reason_label)
    assert_equal [ @pick ], @org.stock_transactions.includes(:source).where(kind: "pick").to_a, "preloading skips a source that's gone"
    assert_equal 7, level(@gloves, @shop)
    assert Inventory::Verifier.new(@org).run.ok?
  end

  test "Activity lists it and opens it" do
    get stock_transactions_path(org)
    assert_response :success
    assert_select "a[href=?]", stock_transaction_path(@pick, **org), text: /Picked · Gloves.*WO-1180 · PL-00012 · Van order/m
    assert_select "select#kind option", text: "Picked", count: 0, message: "nothing new is picked, so it isn't a type to filter by"

    get stock_transactions_path(org.merge(kind: "pick"))
    assert_select "a[href=?]", stock_transaction_path(@pick, **org)

    get stock_transaction_path(@pick, **org)
    assert_response :success
    assert_select "h1", "Picked"
    assert_select "td", text: "Picked"
    assert_match "Job reference:", response.body
  end

  test "the item's history and recent changes show it" do
    get history_item_path(@gloves, **org)
    assert_response :success
    assert_select "a[href=?]", stock_transaction_path(@pick, **org), text: /Picked · Shop/

    get item_path(@gloves, **org)
    assert_response :success
    assert_select "a[href=?]", stock_transaction_path(@pick, **org)
  end

  test "reports and their downloads include it" do
    get report_path("movements", **org)
    assert_response :success
    assert_match "Picked", response.body
    get report_path("movements", **org, format: :csv)
    assert_match(/Gloves,.*Picked,-3/, response.body)

    get report_path("usage", **org)
    assert_response :success
    assert_select "td", text: "WO-1180"
    assert Reports::FullExport.new(@org).xlsx.present?
  end

  test "it can still be reversed" do
    post reverse_stock_transaction_path(@pick, **org), params: { note: "Wrong van" }
    assert_equal 10, level(@gloves, @shop)
    assert @pick.reload.reversed?
  end

  test "the audit log names a pick list that's gone" do
    get settings_audit_log_path(**org)
    assert_response :success
    assert_match "Pick List #12 (deleted)", response.body
  end
end
