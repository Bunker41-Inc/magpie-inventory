require "test_helper"

# Scenario I: a member of Organization A attempts to reach Organization B's
# data through URLs, forged parameters, scans, label links and files.
class TenantIsolationTest < ActionDispatch::IntegrationTest
  setup do
    @org_a, @user_a, @owner_a = setup_org(name: "Alpha")
    @org_b, @user_b, @owner_b = setup_org(name: "Bravo")
    @loc_a = create_location(@org_a, name: "A shelf")
    @loc_b = create_location(@org_b, name: "B shelf")
    @item_b = create_item(@org_b, name: "Secret widget")
    @item_b.item_barcodes.create!(organization: @org_b, value: "BRAVO-CODE-1")
    @txn_b = stock!(@item_b, @loc_b, 7, actor: @owner_b).stock_transaction
    sign_in @user_a
  end

  test "B's organization pages are not found for A" do
    get "/o/#{@org_b.slug}/"
    assert_response :not_found
    get "/o/#{@org_b.slug}/items"
    assert_response :not_found
  end

  test "guessing B's record ids under A's slug finds nothing" do
    a = { script_name: "/o/#{@org_a.slug}" }
    get item_path(@item_b, **a)
    assert_response :not_found
    get edit_item_path(@item_b, **a)
    assert_response :not_found
    patch item_path(@item_b, **a), params: { item: { name: "Hacked" } }
    assert_response :not_found
    get location_path(@loc_b, **a)
    assert_response :not_found
    get stock_transaction_path(@txn_b, **a)
    assert_response :not_found
    assert_equal "Secret widget", @item_b.reload.name
  end

  test "forged ids in stock operations cannot touch B's stock" do
    a = { script_name: "/o/#{@org_a.slug}" }
    post adjustments_path(a.merge(item_id: @item_b.id)), params: { idempotency_key: "x", location_id: @loc_b.id, adjustment: { change: "remove", quantity: "7", reason: "loss" } }
    assert_response :not_found
    item_a = create_item(@org_a)
    post transfers_path(a.merge(item_id: item_a.id)), params: { idempotency_key: "y", from_location_id: @loc_a.id, to_location_id: @loc_b.id, transfer: { quantity: "1" } }
    assert_response :unprocessable_content
    assert_equal 7, level(@item_b, @loc_b)
  end

  test "forged category ids from B are rejected on A's items" do
    category_b = @org_b.categories.create!(name: "B category")
    post items_path(script_name: "/o/#{@org_a.slug}"), params: { idempotency_key: "z", item: { name: "Mine", category_id: category_b.id } }
    assert_response :unprocessable_content
    assert_not @org_a.items.exists?(name: "Mine")
  end

  test "scanning B's barcode or label code inside A resolves to nothing" do
    post scan_path(script_name: "/o/#{@org_a.slug}", format: :json), params: { code: "BRAVO-CODE-1" }
    assert_equal "unknown", response.parsed_body["status"]
    post scan_path(script_name: "/o/#{@org_a.slug}", format: :json), params: { code: @item_b.code }
    assert_equal "unknown", response.parsed_body["status"]
    post scan_path(script_name: "/o/#{@org_a.slug}", format: :json), params: { code: "https://evil.example/s/#{@item_b.code}" }
    assert_equal "unknown", response.parsed_body["status"]
  end

  test "printed label links for B's items 404 for A" do
    get label_link_path(@item_b.code)
    assert_response :not_found
    get label_link_path(@loc_b.code)
    assert_response :not_found
  end

  test "B's attachments are not served to A" do
    @item_b.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "x.png", content_type: "image/png")
    signed_id = @item_b.photos.first.blob.signed_id
    get file_path(signed_id, script_name: "/o/#{@org_a.slug}")
    assert_response :not_found
    get file_path(signed_id, script_name: "/o/#{@org_b.slug}")
    assert_response :not_found

    sign_in @user_b
    get file_path(signed_id, script_name: "/o/#{@org_b.slug}")
    assert_response :success
  end

  test "Active Storage's public blob routes are disabled" do
    @item_b.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "x.png", content_type: "image/png")
    signed_id = @item_b.photos.first.blob.signed_id
    %w[redirect proxy].each do |kind|
      get "/rails/active_storage/blobs/#{kind}/#{signed_id}/x.png"
      assert_response :not_found
    end
  end

  test "search inside A does not return B's items" do
    get search_path(script_name: "/o/#{@org_a.slug}", q: "Secret", format: :json)
    assert_empty response.parsed_body["items"]
  end
end
