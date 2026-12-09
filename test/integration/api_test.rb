require "test_helper"

class ApiTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @loc = create_location(@org, name: "Main")
    @other_loc = create_location(@org, name: "Back")
    @item = create_item(@org, name: "Cable ties")
    @item.item_barcodes.create!(organization: @org, value: "TIE-100")
    stock!(@item, @loc, 20, actor: @owner)
    @token = ApiToken.issue!(organization: @org, user: @user, name: "Test", scopes: %w[read write stock counts sync])
  end

  def auth(token = @token) = { "Authorization" => "Bearer #{token.token}", "Accept" => "application/json" }

  test "requests without a valid token are rejected" do
    get "/api/v1/items"
    assert_response :unauthorized
    get "/api/v1/items", headers: { "Authorization" => "Bearer mgp_nope" }
    assert_response :unauthorized
    @token.revoke!
    get "/api/v1/items", headers: auth
    assert_response :unauthorized
    assert_equal "unauthorized", response.parsed_body.dig("error", "code")
  end

  test "tokens stop working when the membership is removed or suspended" do
    @user.membership_for(@org).update_columns(status: "suspended")
    get "/api/v1/me", headers: auth
    assert_response :unauthorized
  end

  test "lists items with stock and keyset pagination" do
    create_item(@org, name: "Zip ties")
    get "/api/v1/items", params: { limit: 1 }, headers: auth
    assert_response :success
    body = response.parsed_body
    assert_equal 1, body["data"].size
    assert body.dig("meta", "has_more")
    get "/api/v1/items/#{@item.id}", headers: auth
    assert_equal "20", response.parsed_body.dig("data", "stock", 0, "quantity")
  end

  test "the summary for the iPhone app's widgets: Home's stock health, and what's out or low, out first" do
    low = create_item(@org, name: "Gloves", min_quantity: 10)
    stock!(low, @loc, 3, actor: @owner)
    create_item(@org, name: "Tape") # nothing on hand and no minimum: out, not stocked, not at risk
    create_item(@org, name: "Rivets", min_quantity: 2) # out
    healthy = create_item(@org, name: "Bolts", min_quantity: 1)
    stock!(healthy, @loc, 50, actor: @owner)
    device = ApiToken.issue!(organization: @org, user: @user, name: "Phone", kind: "device", scopes: NativeDevicesController::DEVICE_SCOPES)

    get "/api/v1/summary", headers: auth(device)
    assert_response :success
    body = response.parsed_body
    assert_equal({ "slug" => @org.slug, "name" => @org.name }, body["organization"])
    assert_equal({ "healthy" => 1, "low" => 1, "out" => 1, "on_order" => 0, "not_stocked" => 1, "no_minimum" => 1, "total" => 5,
                   "healthy_percent" => 20, "at_risk_percent" => 40 }, body["health"])
    assert_equal [ %w[Rivets out 0], %w[Gloves low 3] ], body["running_low"].map { |i| i.values_at("name", "status", "quantity_on_hand") }
    assert body["generated_at"].present?

    sync_only = ApiToken.issue!(organization: @org, user: @user, name: "Sync", scopes: %w[sync])
    get "/api/v1/summary", headers: auth(sync_only)
    assert_response :forbidden
  end

  test "scopes are enforced" do
    read_only = ApiToken.issue!(organization: @org, user: @user, name: "RO", scopes: %w[read])
    post "/api/v1/adjustments", params: { item_id: @item.id, location_id: @loc.id, change: "add", quantity: "1", reason: "receipt" },
                                headers: auth(read_only).merge("Idempotency-Key" => "k")
    assert_response :forbidden
    assert_equal 20, level(@item, @loc)
  end

  test "adjustments and transfers are idempotent by Idempotency-Key" do
    2.times do
      post "/api/v1/adjustments", params: { item_id: @item.id, location_id: @loc.id, change: "remove", quantity: "3", reason: "usage", job_reference: "RO 4512" },
                                  headers: auth.merge("Idempotency-Key" => "same-key")
    end
    assert response.parsed_body["replayed"]
    assert_equal "RO 4512", response.parsed_body.dig("data", "job_reference"), "the work order it went to (ADR-064)"
    assert_equal 17, level(@item, @loc)

    post "/api/v1/transfers", params: { item_id: @item.id, from_location_id: @loc.id, to_location_id: @other_loc.id, quantity: "2" },
                              headers: auth.merge("Idempotency-Key" => "move-1")
    assert_response :created
    assert_equal 2, level(@item, @other_loc)

    post "/api/v1/adjustments", params: { item_id: @item.id, location_id: @loc.id, change: "remove", quantity: "999", reason: "usage" },
                                headers: auth.merge("Idempotency-Key" => "too-many")
    assert_response :unprocessable_content
  end

  test "another organization's records are not found through the API" do
    other_org, _, other_owner = setup_org
    foreign_item = create_item(other_org)
    foreign_loc = create_location(other_org)
    stock!(foreign_item, foreign_loc, 5, actor: other_owner)
    get "/api/v1/items/#{foreign_item.id}", headers: auth
    assert_response :not_found
    post "/api/v1/adjustments", params: { item_id: foreign_item.id, location_id: foreign_loc.id, change: "remove", quantity: "5", reason: "loss" },
                                headers: auth.merge("Idempotency-Key" => "x")
    assert_response :not_found
    assert_equal 5, level(foreign_item, foreign_loc)
  end

  test "scan resolution is tenant-scoped" do
    post "/api/v1/scans", params: { code: "TIE-100" }, headers: auth
    assert_equal "found", response.parsed_body["status"]
    assert_equal @item.id, response.parsed_body.dig("item", "id")
  end

  test "counting through the API respects blind counts and is idempotent" do
    member_user = create_user
    add_member(@org, member_user, "member")
    member_token = ApiToken.issue!(organization: @org, user: member_user, name: "Phone", scopes: %w[counts sync read])
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", blind: true).tap(&:save).count

    get "/api/v1/stock_counts/#{count.id}", headers: auth(member_token)
    line = response.parsed_body.dig("data", "lines", 0)
    assert_not line.key?("expected_quantity"), "blind counts hide expected quantities from counters"

    2.times do
      post "/api/v1/stock_counts/#{count.id}/entries", params: { client_uuid: "api-1", code: "TIE-100", location_id: @loc.id }, headers: auth(member_token)
    end
    assert_equal "1", response.parsed_body.dig("line", "counted_quantity")
  end

  test "offline mutations apply once, report conflicts, and never use last-write-wins" do
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    line = count.lines.find_by!(item: @item, location: @loc)
    mutations = [
      { id: "m1", type: "count_entry.create", payload: { count_id: count.id, line_id: line.id, quantity: "5" }, recorded_at: 1.minute.ago.iso8601 },
      { id: "m2", type: "adjustment.create", payload: { item_id: @item.id, location_id: @loc.id, change: "remove", quantity: "2", reason: "usage" } },
      { id: "m3", type: "adjustment.create", payload: { item_id: @item.id, location_id: @loc.id, change: "set", quantity: "10", expected_quantity: "20", note: "recount" } },
      { id: "m4", type: "adjustment.create", payload: { item_id: @item.id, location_id: @loc.id, change: "set", quantity: "10", note: "no base" } },
      { id: "m5", type: "bogus.type", payload: {} }
    ]
    post "/api/v1/sync/mutations", params: { mutations:, sent_at: Time.current.iso8601 }, headers: auth, as: :json
    results = response.parsed_body["results"].index_by { |r| r["id"] }
    assert_equal "applied", results["m1"]["status"]
    assert_equal "applied", results["m2"]["status"]
    assert_equal "conflict", results["m3"]["status"], "the device saw 20, but the server has 18 now"
    assert_equal "18", results["m3"]["current_quantity"]
    assert_equal "rejected", results["m4"]["status"]
    assert_equal "rejected", results["m5"]["status"]
    assert_equal 18, level(@item, @loc)
    assert_equal 5, line.reload.counted_quantity

    # Replaying the whole batch changes nothing.
    post "/api/v1/sync/mutations", params: { mutations:, sent_at: Time.current.iso8601 }, headers: auth, as: :json
    assert(response.parsed_body["results"].all? { |r| r["replayed"] })
    assert_equal 18, level(@item, @loc)
    assert_equal 5, line.reload.counted_quantity
  end

  test "an offline mutation without a usable id is rejected on its own; the rest of the batch still applies" do
    mutations = [
      { type: "adjustment.create", payload: { item_id: @item.id, location_id: @loc.id, change: "remove", quantity: "1", reason: "usage" } },
      { id: "x" * 101, type: "adjustment.create", payload: { item_id: @item.id, location_id: @loc.id, change: "remove", quantity: "1", reason: "usage" } },
      { id: "ok-1", type: "adjustment.create", payload: { item_id: @item.id, location_id: @loc.id, change: "remove", quantity: "2", reason: "usage" } }
    ]
    post "/api/v1/sync/mutations", params: { mutations:, sent_at: Time.current.iso8601 }, headers: auth, as: :json
    assert_response :success
    results = response.parsed_body["results"]
    assert_equal %w[rejected rejected applied], results.pluck("status")
    assert_equal %w[invalid invalid], results.first(2).pluck("code")
    assert_equal 18, level(@item, @loc), "only the operation with an id changed stock"
  end

  test "sync snapshot and changes feed" do
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    get "/api/v1/sync/snapshot", params: { count_id: count.id }, headers: auth
    assert_response :success
    cursor = response.parsed_body["cursor"]
    assert_equal count.lines.count, response.parsed_body.dig("count", "lines").size

    travel 10.seconds do
      @item.update!(name: "Cable ties (black)")
      create_item(@org, name: "Gone").tap(&:archive!)
    end
    get "/api/v1/sync/changes", params: { since: cursor }, headers: auth
    body = response.parsed_body
    assert_includes body["items"].map { |i| i["name"] }, "Cable ties (black)"
    assert_includes body["tombstones"].map { |t| t["type"] }, "Item"
  end

  test "the native app gets a device token from a signed-in session" do
    sign_in @user
    post "/o/#{@org.slug}/native/device_token", params: { device_id: "dev-1", device_name: "iPhone", platform: "ios", app_version: "1.0" }
    assert_response :success
    secret = response.parsed_body["token"]
    assert secret.start_with?("mgp_")
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{secret}" }
    assert_equal @org.slug, response.parsed_body.dig("organization", "slug")
    # Re-registering the same device revokes the previous token.
    post "/o/#{@org.slug}/native/device_token", params: { device_id: "dev-1", platform: "ios" }
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{secret}" }
    assert_response :unauthorized
  end

  test "native path configuration is served" do
    get "/configurations/ios_v1.json"
    assert_response :success
    assert response.parsed_body["rules"].any?
    assert_equal "ios", response.parsed_body["platform"]
    get "/configurations/android_v1.json"
    assert_equal "android", response.parsed_body["platform"]
  end
end

class NativeSupportTest < ActionDispatch::IntegrationTest
  test "app association files are served" do
    get "/.well-known/apple-app-site-association"
    assert_response :success
    assert response.parsed_body.key?("applinks")
    get "/.well-known/assetlinks.json"
    assert_response :success
  end

  test "scan page resolves ?code= directly (native Scan tab)" do
    org, user, = setup_org
    item = create_item(org, name: "Saw")
    sign_in user
    get "/o/#{org.slug}/scan", params: { code: item.code }
    assert_redirected_to "/o/#{org.slug}/items/#{item.id}"
    get "/o/#{org.slug}/scan", params: { code: "UNKNOWN" }
    assert_response :success
    assert_match "don't recognize", response.body
  end
end
