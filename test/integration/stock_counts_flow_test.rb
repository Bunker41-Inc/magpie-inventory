require "test_helper"

class StockCountsFlowTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    @item.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    stock!(@item, @shelf, 10, actor: @owner)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "create, count by scan and by typing, review, resolve and complete through the UI" do
    get new_stock_count_path(org)
    assert_response :success

    post stock_counts_path(org), params: { stock_count: { name: "Shelf check", scope_kind: "locations", location_ids: [ @shelf.id ], blind: "1", start_now: "1" } }
    count = @org.stock_counts.last
    assert_redirected_to stock_count_path(count, **org)
    assert count.in_progress?
    assert count.blind?

    get stock_count_path(count, **org)
    assert_response :success
    assert_select "[data-line-id]", 1
    assert_no_match(/expected/, css_select("[data-line-id]").text, "blind counts hide expected quantities")

    post stock_count_entries_path(count, **org, format: :json), params: { client_uuid: "u1", code: "GLOVE-1", location_id: @shelf.id, quantity: "1" }, as: :json
    assert_equal "ok", response.parsed_body["status"]
    post stock_count_entries_path(count, **org, format: :json), params: { client_uuid: "u1", code: "GLOVE-1", location_id: @shelf.id, quantity: "1" }, as: :json
    assert response.parsed_body["replayed"]
    line = count.lines.sole
    post stock_count_entries_path(count, **org, format: :json), params: { client_uuid: "u2", line_id: line.id, quantity: "8", mode: "set" }, as: :json
    assert_equal "8", response.parsed_body.dig("line", "counted_quantity")
    assert_equal 100, response.parsed_body.dig("progress", "percent")

    post stock_count_entries_path(count, **org, format: :json), params: { client_uuid: "u3", code: "NOPE", location_id: @shelf.id }, as: :json
    assert_equal "unknown", response.parsed_body["status"]

    post submit_stock_count_path(count, **org)
    assert_redirected_to finished_stock_count_path(count, **org)
    get review_stock_count_path(count, **org)
    assert_response :success
    assert_select "#review-summary"

    post stock_count_entries_path(count, **org, format: :json), params: { client_uuid: "late", line_id: line.id, quantity: "1" }, as: :json
    assert_response :conflict

    patch resolve_stock_count_line_path(count, line, **org), params: { resolution: "adjust" }
    post complete_stock_count_path(count, **org), params: { uncounted_policy: "keep" }
    assert count.reload.completed?
    assert_equal 8, level(@item, @shelf)

    get report_stock_count_path(count, **org, format: :csv)
    assert_response :success
    assert_match "Gloves", response.body
    get report_stock_count_path(count, **org, format: :pdf)
    assert_equal "application/pdf", response.media_type
  end

  test "a category count lists the items in it and in the categories inside it" do
    tools = @org.categories.create!(name: "Tools")
    drills = @org.categories.create!(name: "Drills", parent: tools)
    saw = create_item(@org, name: "Saw", category: tools)
    drill = create_item(@org, name: "Drill", category: drills)
    [ saw, drill ].each { |item| stock!(item, @shelf, 1, actor: @owner) }
    @item.update!(category: @org.categories.create!(name: "Safety gear"))

    get new_stock_count_path(org)
    assert_select "input[type=radio][value=categories]"
    assert_select "label", text: "Tools › Drills"
    post stock_counts_path(org), params: { stock_count: { scope_kind: "categories", category_ids: [ tools.id ], start_now: "1" } }
    count = @org.stock_counts.last
    assert_equal({ "category_ids" => [ tools.id ] }, count.scope)
    assert_equal [ "Drill", "Saw" ], count.lines.map { |line| line.item.name }.sort
    assert_equal "categories: Tools", count.scope_description
    assert Counts::Scope.new(count).includes?(drill, @shelf)
    assert_not Counts::Scope.new(count).includes?(@item, @shelf)
  end

  test "recount from review sends lines back to counting" do
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    line = count.lines.sole
    Counts::RecordEntry.call(count:, actor: @owner, client_uuid: "x", line:, quantity: 3)
    Counts::Workflow.submit!(count:, actor: @owner)
    post recount_stock_count_lines_path(count, **org), params: { line_ids: [ line.id ], note: "again" }
    assert count.reload.in_progress?
    assert line.reload.recount?
  end

  test "entries to another organization's count are not found" do
    other_org, _, other_owner = setup_org
    other_item = create_item(other_org)
    other_loc = create_location(other_org)
    stock!(other_item, other_loc, 1, actor: other_owner)
    count = Counts::Create.new(organization: other_org, actor: other_owner, scope_kind: "everything").tap(&:save).count
    post stock_count_entries_path(count, **org, format: :json), params: { client_uuid: "evil", line_id: count.lines.first.id, quantity: "99", mode: "set" }, as: :json
    assert_response :not_found
    assert_nil count.lines.first.reload.counted_quantity
  end

  test "members not assigned to a count cannot see or count it" do
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", assignee_ids: [ @user.id ]).tap(&:save).count
    member_user = create_user
    add_member(@org, member_user, "member")
    sign_in member_user
    get stock_count_path(count, **org)
    assert_response :not_found
  end

  test "count index, schedules and new schedule render" do
    [ stock_counts_path(org), count_templates_path(org), new_count_template_path(org) ].each do |path|
      get path
      assert_response :success, path
    end
    post count_templates_path(org), params: { count_template: { name: "Daily cycle", frequency: "daily", interval: "1", next_run_on: Date.current.to_s, cycle_size: "1", active: "1" } }
    template = @org.count_templates.sole
    count = Counts::FromTemplate.call(template)
    assert count.in_progress?
    assert_equal "cycle", count.count_type
    assert template.reload.next_run_on > Date.current
  end
end

class StockCountsOfflineSupportTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    @item.item_barcodes.create!(organization: @org, value: "012345678905")
    stock!(@item, @shelf, 10, actor: @owner)
    sign_in @user
  end

  test "the counting screen is marked offline-cacheable and offers a snapshot" do
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", blind: true).tap(&:save).count
    get "/o/#{@org.slug}/counts/#{count.id}"
    assert_equal "1", response.headers["X-Offline-Cacheable"]
    get "/o/#{@org.slug}/counts/#{count.id}/snapshot.json"
    line = response.parsed_body["lines"].sole
    assert_equal [ "012345678905" ], line["barcodes"]
    assert_equal @item.code, line["item_code"]
  end

  test "the snapshot carries what the counting screen shows of each line, to draw it offline" do
    aisle = create_location(@org, name: "Aisle 4")
    bin = create_location(@org, name: "Bin 2", parent: aisle)
    bolts = create_item(@org, name: "Bolts", sku: "BLT-10")
    bolts.item_packs.create!(organization: @org, name: "Box", quantity: 50)
    stock!(bolts, bin, 120, actor: @owner)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count

    get "/o/#{@org.slug}/counts/#{count.id}/snapshot.json"
    lines = response.parsed_body["lines"].index_by { |l| l["item_name"] }
    assert_equal "Aisle 4 › Bin 2", lines["Bolts"]["location_path"]
    assert_equal [ aisle.id ], lines["Bolts"]["location_ancestor_ids"], "to count at the aisle, bins and all"
    assert_equal [ "BLT-10", "ea", false, false ], lines["Bolts"].values_at("sku", "unit", "track_lots", "added")
    assert_equal "120", lines["Bolts"]["expected_quantity"]
    assert_equal "Box (50 ea)", lines["Bolts"]["packs"].sole["label"]
    assert_equal "Shelf", lines["Gloves"]["location_path"]
  end

  test "ordinary pages are never marked offline-cacheable; the items list is, and an item's page stands in for all of them" do
    [ "/o/#{@org.slug}/locations", "/o/#{@org.slug}/settings/organization", "/o/#{@org.slug}/items/#{@item.id}/history" ].each do |path|
      get path
      assert_response :success, path
      assert_nil response.headers["X-Offline-Cacheable"], path
      assert_nil response.headers["X-Offline-Shell"], path
    end
    get "/o/#{@org.slug}/items"
    assert_equal "1", response.headers["X-Offline-Cacheable"]
    assert_difference -> { RecentView.count }, 0, "the service worker fetching it ahead isn't a view" do
      get "/o/#{@org.slug}/items/#{@item.id}", headers: { "X-Offline-Warm" => "1" }
    end
    assert_equal "1", response.headers["X-Offline-Shell"]
    @item.archive!
    get "/o/#{@org.slug}/items/#{@item.id}"
    assert_nil response.headers["X-Offline-Shell"], "an archived item's page doesn't stand in for live ones"
    get "/offline"
    assert_response :success
    get "/service-worker.js"
    assert_response :success
    assert_match "X-Offline-Cacheable", response.body
  end
end
