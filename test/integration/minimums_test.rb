require "test_helper"

# Minimum by location (ADR-025) through the item page, the dashboard, the
# low-stock list, the attention tab, reordering, the API and import.
class MinimumsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[purchasing])
    @warehouse = create_location(@org, name: "Warehouse")
    @van = create_location(@org, name: "Van 3", kind: "vehicle")
    @gloves = create_item(@org, name: "Gloves")
    stock!(@gloves, @warehouse, 40, actor: @owner)
    stock!(@gloves, @van, 1, actor: @owner)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "set, change and remove a location's minimum from the item page" do
    get item_path(@gloves, **org)
    assert_select "#minimums h2", "Minimum by location"
    assert_select "#new_minimum_location option", text: "Van 3"

    post item_minimums_path(@gloves, **org), params: { location_id: @van.id, min_quantity: "3", reorder_quantity: "10" }
    assert_redirected_to item_path(@gloves, anchor: "minimums", **org)
    level = @gloves.reorder_levels.sole
    assert_equal [ @van, 3, 10 ], [ level.location, level.min_quantity, level.reorder_quantity ]

    follow_redirect!
    assert_select "#minimums li", text: /Van 3.*Minimum 3.*reorder 10.*1.*Low stock/m
    assert_select "#new_minimum_location option", text: "Van 3", count: 0

    patch item_minimum_path(@gloves, level, **org), params: { min_quantity: "1,000", reorder_quantity: "" }
    assert_equal [ 1000, nil ], [ level.reload.min_quantity, level.reorder_quantity ]

    patch item_minimum_path(@gloves, level, **org), params: { min_quantity: "-2" }
    assert_equal 1000, level.reload.min_quantity
    assert_match "greater than or equal to 0", flash[:alert]

    delete item_minimum_path(@gloves, level, **org)
    assert_empty @gloves.reorder_levels
    assert_equal %w[item.minimum_set item.minimum_set item.minimum_removed], @org.audit_events.where(auditable: @gloves).order(:id).pluck(:action).last(3)
  end

  test "organizations with one location don't see the section" do
    org, user, owner = setup_org
    item = create_item(org, name: "Tape")
    create_location(org, name: "Only place")
    sign_in user
    get item_path(item, script_name: "/o/#{org.slug}")
    assert_select "#minimums", count: 0
    assert owner
  end

  test "location-restricted managers set minimums only where they work; viewers and archived items can't" do
    manager = add_member(@org, nil, "manager", locations: [ @warehouse ])
    sign_in manager.user
    get item_path(@gloves, **org)
    assert_select "#new_minimum_location option", text: "Warehouse"
    assert_select "#new_minimum_location option", text: "Van 3", count: 0

    post item_minimums_path(@gloves, **org), params: { location_id: @van.id, min_quantity: "3" }
    assert_empty @gloves.reorder_levels
    van_level = @org.reorder_levels.create!(item: @gloves, location: @van, min_quantity: 3)
    get item_path(@gloves, **org)
    assert_select "#minimums li", text: /Van 3/, count: 0
    delete item_minimum_path(@gloves, van_level, **org)
    assert ReorderLevel.exists?(van_level.id)

    viewer = add_member(@org, nil, "viewer")
    sign_in viewer.user
    post item_minimums_path(@gloves, **org), params: { location_id: @warehouse.id, min_quantity: "3" }
    assert_not @gloves.reorder_levels.exists?(location: @warehouse)

    sign_in @user
    @gloves.update!(archived_at: Time.current)
    post item_minimums_path(@gloves, **org), params: { location_id: @warehouse.id, min_quantity: "3" }
    assert_not @gloves.reorder_levels.exists?(location: @warehouse)
  end

  test "Home, the low-stock list and the attention tab show location shortfalls to people who can see them" do
    @org.reorder_levels.create!(item: @gloves, location: @van, min_quantity: 3)
    perform_enqueued_jobs(only: StockAlertsJob) { post_stock(@org, @owner, ledger_line(@gloves, @van, 0, "correction", mode: :set)) }

    get dashboard_path(org)
    assert_select "a[href=?]", items_path(stock: "at_risk", **org), text: /1 low/
    get items_path(stock: "low", **org)
    assert_select "a", text: "Gloves"
    get notifications_path(tab: "attention", **org)
    assert_select "#alert-group-stock-none", text: /1 low or out/
    get notifications_path(tab: "attention", group: "stock-none", **org)
    assert_match "Gloves is out at Van 3", response.body

    restricted = add_member(@org, nil, "manager", locations: [ @warehouse ])
    sign_in restricted.user
    get dashboard_path(org)
    assert_select "a[href=?]", items_path(stock: "at_risk", **org), count: 0
    get items_path(stock: "low", **org)
    assert_select "a", text: "Gloves", count: 0
    get notifications_path(tab: "attention", **org)
    assert_select "#alert-group-stock-none", count: 0
    get notifications_path(tab: "attention", group: "stock-none", **org)
    assert_no_match "Gloves is out at Van 3", response.body
  end

  test "reorder from a location shortfall: the draft order ships to that location" do
    @gloves.update!(vendor: @org.vendors.create!(name: "Safety Supply"))
    @org.reorder_levels.create!(item: @gloves, location: @van, min_quantity: 5, reorder_quantity: 12)
    get reorder_suggestions_path(org)
    assert_select "#move-suggestions td", text: "Van 3", count: 1, message: "the warehouse can spare it, so it's a move first (ADR-027)"
    get reorder_suggestions_path(moves: "off", **org)
    assert_select "td", text: "Van 3"
    post reorder_suggestions_path(org), params: { keys: [ "#{@gloves.id}-#{@van.id}" ], moves: "off" }
    po = @org.purchase_orders.sole
    assert_equal @van, po.ship_to_location
    assert_equal [ 12 ], po.lines.map(&:quantity_ordered)

    restricted = add_member(@org, nil, "manager", locations: [ @warehouse ])
    sign_in restricted.user
    get reorder_suggestions_path(org)
    assert_response :success
    assert_select "td", text: "Van 3", count: 0
  end

  test "API: read minimums with the item, set and remove them" do
    token = ApiToken.issue!(organization: @org, user: @user, name: "Test", scopes: %w[read write])
    headers = { "Authorization" => "Bearer #{token.token}", "Accept" => "application/json" }

    put "/api/v1/items/#{@gloves.id}/minimums/#{@van.id}", params: { minimum: { min_quantity: "3", reorder_quantity: "10" } }, headers:, as: :json
    assert_response :created
    assert_equal({ "min_quantity" => "3", "on_hand" => "1", "status" => "low" }, response.parsed_body["data"].slice("min_quantity", "on_hand", "status"))
    put "/api/v1/items/#{@gloves.id}/minimums/#{@van.id}", params: { minimum: { min_quantity: "1" } }, headers:, as: :json
    assert_response :ok

    get "/api/v1/items/#{@gloves.id}", headers: headers
    assert_equal [ [ @van.id, "1", "10" ] ], response.parsed_body.dig("data", "minimums").map { |m| m.values_at("location_id", "min_quantity", "reorder_quantity") }

    delete "/api/v1/items/#{@gloves.id}/minimums/#{@van.id}", headers: headers
    assert_response :no_content
    assert_empty @gloves.reorder_levels

    restricted = add_member(@org, nil, "manager", locations: [ @warehouse ])
    other = ApiToken.issue!(organization: @org, user: restricted.user, name: "Warehouse", scopes: %w[read write])
    put "/api/v1/items/#{@gloves.id}/minimums/#{@van.id}", params: { minimum: { min_quantity: "3" } },
                                                         headers: { "Authorization" => "Bearer #{other.token}" }, as: :json
    assert_response :not_found
  end

  test "import sets a minimum at each row's location" do
    csv = Tempfile.new([ "minimums", ".csv" ])
    csv.write("Name,Location,Quantity,Location minimum,Location reorder quantity\nGloves,Van 3,,4,12\nGloves,Warehouse,,20,\n")
    csv.close
    post imports_path(org), params: { file: Rack::Test::UploadedFile.new(csv.path, "text/csv", original_filename: "minimums.csv") }
    import = @org.imports.sole
    assert_equal %w[location_min_quantity location_reorder_quantity], import.mapping.values_at("3", "4")
    patch import_path(import, **org), params: { mapping: import.mapping, update_existing: "1" }
    perform_enqueued_jobs { post start_import_path(import, **org) }

    levels = @gloves.reorder_levels.includes(:location).map { |l| [ l.location.name, l.min_quantity.to_i, l.reorder_quantity&.to_i ] }.sort
    assert_equal [ [ "Van 3", 4, 12 ], [ "Warehouse", 20, nil ] ], levels
  ensure
    csv&.unlink
  end

  test "the dashboard's stock health card and the item list's health and freshness filters" do
    create_item(@org, name: "Tape").then { |tape| stock!(tape, @warehouse, 5, actor: @owner) }
    @org.reorder_levels.create!(item: @gloves, location: @van, min_quantity: 3)

    get dashboard_path(org)
    assert_select "section[aria-labelledby=stock-health]" do
      assert_select "h2", "Stock health"
      assert_select "a[href=?]", items_path(stock: "low", **org), text: /Low\s*1/
      assert_select "a[href=?]", items_path(stock: "no_min", **org), text: /No minimum set\s*1/
      assert_select "#stock-health-sum", text: "1 of 2 low or out · 1 with no minimum"
    end

    get items_path(stock: "no_min", **org)
    assert_select "a", text: "Tape"
    assert_select "a", text: "Gloves", count: 0
    get items_path(stock: "healthy", **org)
    assert_select "a", text: "Gloves", count: 0
    assert_select "select[name=counted] option", text: "Never counted"
    get items_path(counted: "never", **org)
    assert_select "a", text: "Tape"
  end
end
