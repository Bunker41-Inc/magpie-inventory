require "test_helper"

# Crew screens (ADR-033): a role setting that gives store staff a simple Home
# (today's counts, waste, deliveries, moves), a short menu, a waste log and a
# deliveries page, on the web, the installed web app and the native apps.
class CrewScreensTest < ActionDispatch::IntegrationTest
  def native = { "User-Agent" => "Magpie iOS/1.0.0; Hotwire Native iOS; Turbo Native iOS" }

  setup do
    @org, @owner_user, @owner = setup_org(use_case: "cafe", features: %w[lots purchasing])
    @cafe = create_location(@org, name: "Queen St", kind: "store")
    @fridge = create_location(@org, name: "Fridge", kind: "room", parent: @cafe)
    @other = create_location(@org, name: "King St", kind: "store")
    @milk = create_item(@org, name: "Oat milk")
    stock!(@milk, @fridge, 12)
    @crew_user = create_user(name: "Sam Crew")
    @crew = add_member(@org, @crew_user, "crew", locations: [ @cafe ])
  end

  def org = { script_name: "/o/#{@org.slug}" }

  # ---- the role -----------------------------------------------------------------

  test "every organization has a built-in Crew role on the crew screens" do
    role = @org.role_for(:crew)
    assert role.system?
    assert role.crew_screens?
    assert_equal %w[checkouts.manage counts.perform purchasing.receive stock.adjust stock.move], role.permissions
    assert_equal %w[owner admin manager member crew viewer], @org.roles.ordered.map(&:key)
    refute @org.role_for(:member).crew_screens?
  end

  test "owners always get the full app" do
    owner_role = @org.role_for(:owner)
    owner_role.crew_screens = true
    refute owner_role.valid?
  end

  # ---- Home -------------------------------------------------------------------------

  test "a crew member's Home is Today: counts to do, the everyday jobs and today's waste, no numbers or reports" do
    sign_in @owner_user
    post stock_counts_path(org), params: { stock_count: { name: "Closing count", scope_kind: "locations", location_ids: [ @cafe.id ], start_now: "1" } }
    sign_in @crew_user

    get dashboard_path(org)
    assert_select "h1", "Today"
    assert_match "Queen St", response.body, "their store"
    assert_select "#crew-counts ~ * a[href=?]", stock_count_path(@org.stock_counts.last, **org), text: /Closing count/
    assert_select "nav[aria-label='Everyday jobs'] a", text: /Log waste/
    assert_select "nav[aria-label='Everyday jobs'] a", text: /Delivery arrived/
    assert_select "nav[aria-label='Everyday jobs'] a", text: /Move stock/
    assert_select "nav[aria-label='Everyday jobs'] a", text: /Find an item/
    assert_match "Nothing logged yet today.", response.body
    assert_no_match "Inventory value", response.body
    assert_no_match "Recent activity", response.body
  end

  test "the menu is the day's jobs: no reports, activity, locations or purchase orders" do
    sign_in @crew_user
    get dashboard_path(org)
    nav = css_select("aside nav[aria-label=Primary] a").map { |a| a.text.squish }
    assert_equal [ "Home", "Counts", "Log waste", "Delivery arrived", "Move stock", "Items" ], nav
  end

  test "the native apps' tabs and More page lead to the same screens" do
    sign_in @crew_user
    get go_path("home"), headers: native
    assert_redirected_to "/o/#{@org.slug}/"
    follow_redirect!(headers: native)
    assert_select "h1", "Today"
    assert_select "body.native"

    get more_path(org), headers: native
    assert_select "nav[aria-label=More] a", text: /Log waste/
    assert_select "nav[aria-label=More] a", text: /Delivery arrived/
    assert_select "nav[aria-label=More] a", text: /Reports/, count: 0

    get go_path("waste"), headers: native
    assert_redirected_to "/o/#{@org.slug}/waste"
  end

  test "everyone else keeps the full Home, and food businesses get Waste in the menu" do
    sign_in @owner_user
    get dashboard_path(org)
    assert_select "h1", text: "Today", count: 0
    assert_select "aside nav[aria-label=Primary] a[href=?]", waste_path(org), text: "Log waste"
  end

  test "lots that expire soon are listed to use first, and expired ones can be thrown out from there" do
    cream = create_item(@org, name: "Cream", track_lots: true)
    lot = cream.lots.create!(organization: @org, number: "B12", expires_on: Date.yesterday)
    soon = cream.lots.create!(organization: @org, number: "B13", expires_on: Date.tomorrow)
    cream.lots.create!(organization: @org, number: "B14", expires_on: 20.days.from_now.to_date).then { |later| post_stock(@org, @owner, [ ledger_line(cream, @fridge, 2, lot: later) ]) }
    post_stock(@org, @owner, [ ledger_line(cream, @fridge, 3, lot:), ledger_line(cream, @fridge, 6, lot: soon) ])
    sign_in @crew_user

    get dashboard_path(org)
    assert_select "#crew-use-first", text: "Use or throw out first", message: "an expired lot isn't something to use"
    assert_select "#crew-use-first + p", text: /Expired, or expiring in the next 3 days/
    assert_match "lot B12 expired yesterday", response.body
    assert_match "lot B13 expires tomorrow", response.body
    assert_no_match "lot B14", response.body, "not for weeks"
    assert_select "a[href=?]", waste_path(**org, item_id: cream.id, location_id: @fridge.id, lot_id: lot.id, reason: "expired"), text: "Throw out"
    assert_select "a", text: "Throw out", count: 1
  end

  # ---- Log waste ----------------------------------------------------------------------

  test "waste: find the item, say why, how many and where; stock goes down and it's listed" do
    sign_in @crew_user
    get waste_path(**org, q: "oat")
    assert_select "a[href=?]", waste_path(**org, item_id: @milk.id), text: /Oat milk/

    get waste_path(**org, item_id: @milk.id)
    assert_select "input[type=radio][name=reason]", 4
    assert_select "select#location_id option[selected][value=?]", @fridge.id.to_s

    post waste_path(org), params: { item_id: @milk.id, location_id: @fridge.id, reason: "spilled", quantity: "2", idempotency_key: SecureRandom.uuid }
    assert_redirected_to waste_path(org)
    follow_redirect!
    assert_match "Logged 2 ea of Oat milk as spilled or dropped.", response.body
    assert_equal 10, level(@milk, @fridge)
    assert_equal "spilled", StockMovement.where(item: @milk).order(:id).last.reason

    get waste_path(org)
    assert_select "#waste-today ~ * .row", text: /Oat milk.*Spilled or dropped/m
    assert_select "a[href=?]", waste_path(**org, item_id: @milk.id), text: "Oat milk", message: "thrown out often"
    get dashboard_path(org)
    assert_select "section[aria-labelledby=crew-waste] .row", text: /Oat milk/
  end

  test "waste needs a reason, and stays put on a retry" do
    sign_in @crew_user
    post waste_path(org), params: { item_id: @milk.id, location_id: @fridge.id, quantity: "1", idempotency_key: SecureRandom.uuid }
    assert_response :unprocessable_content
    assert_match "Choose why it was thrown out", response.body
    assert_equal 12, level(@milk, @fridge)

    key = SecureRandom.uuid
    2.times { post waste_path(org), params: { item_id: @milk.id, location_id: @fridge.id, reason: "expired", quantity: "1", idempotency_key: key } }
    assert_equal 11, level(@milk, @fridge), "the same submission twice counts once"
  end

  test "waste of a lot-tracked item takes the first lot to expire, and says when there's none here" do
    cream = create_item(@org, name: "Cream", track_lots: true)
    later = cream.lots.create!(organization: @org, number: "L2", expires_on: 10.days.from_now.to_date)
    first = cream.lots.create!(organization: @org, number: "L1", expires_on: 2.days.from_now.to_date)
    post_stock(@org, @owner, [ ledger_line(cream, @fridge, 4, lot: later), ledger_line(cream, @fridge, 4, lot: first) ])
    sign_in @crew_user

    get waste_path(**org, item_id: cream.id)
    assert_select "select#lot_id option[selected][value=?]", first.id.to_s
    post waste_path(org), params: { item_id: cream.id, location_id: @fridge.id, reason: "expired", quantity: "1", idempotency_key: SecureRandom.uuid }
    assert_equal 3, level(cream, @fridge, lot: first)
    assert_equal 4, level(cream, @fridge, lot: later)

    post waste_path(org), params: { item_id: cream.id, location_id: @cafe.id, reason: "expired", quantity: "1", idempotency_key: SecureRandom.uuid }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /There's none of Cream at Queen St to throw out/
  end

  test "when stock changes need approval, waste waits for it" do
    @org.update!(require_adjustment_approval: true)
    sign_in @crew_user
    post waste_path(org), params: { item_id: @milk.id, location_id: @fridge.id, reason: "made_wrong", quantity: "1", idempotency_key: SecureRandom.uuid }
    follow_redirect!
    assert_match "sent for approval", response.body
    assert_equal 12, level(@milk, @fridge)
    assert_equal "made_wrong", @org.adjustment_requests.last.reason
  end

  test "only people who can change stock log waste, and only at their places" do
    viewer = create_user
    add_member(@org, viewer, "viewer")
    sign_in viewer
    get waste_path(org)
    assert_response :forbidden

    sign_in @crew_user
    get waste_path(**org, item_id: @milk.id)
    assert_select "select#location_id option[value=?]", @other.id.to_s, count: 0
  end

  test "scanning on Log waste comes back to it with the item chosen; on a delivery, to Add what came in" do
    @milk.item_barcodes.create!(organization: @org, value: "0123456789012")
    sign_in @crew_user
    post scan_path(**org, format: :json), params: { code: "0123456789012", mode: "waste" }
    assert_equal "found", response.parsed_body["status"]
    assert_equal waste_path(**org, item_id: @milk.id), response.parsed_body["next_url"]
    post scan_path(**org, format: :json), params: { code: "0123456789012", mode: "deliver" }
    assert_equal new_adjustment_path(**org, item_id: @milk.id, change: "add", return_to: "deliveries"), response.parsed_body["next_url"]
  end

  # ---- Delivery arrived ---------------------------------------------------------------

  test "deliveries: orders on their way to this store to check in, and anything else added item by item" do
    vendor = @org.vendors.create!(name: "Dairy Co")
    here = @org.purchase_orders.create!(vendor:, ship_to_location: @cafe, status: "ordered", expected_on: Date.current - 2)
    @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Elsewhere Ltd"), ship_to_location: @other, status: "ordered")
    sign_in @crew_user

    get deliveries_path(org)
    assert_select "a[href=?]", new_purchase_order_receipt_path(here, **org), text: /Dairy Co.*expected .*, late.*Receive/m, message: "Check in is for tools"
    assert_no_match "Elsewhere Ltd", response.body, "kept to their own store"
    assert_select "a[href=?]", new_adjustment_path(**org, change: "add", return_to: "deliveries"), text: /Add an item/

    get new_adjustment_path(**org, change: "add", return_to: "deliveries", item_id: @milk.id)
    assert_select "h1", "Add what came in"
    assert_select "input[type=hidden][name=return_to][value=deliveries]"
    post adjustments_path(**org, item_id: @milk.id), params: { location_id: @fridge.id, return_to: "deliveries", idempotency_key: SecureRandom.uuid,
                                                                adjustment: { change: "add", quantity: "6", reason: "receipt" } }
    assert_redirected_to deliveries_path(org)
    follow_redirect!
    assert_select "#deliveries-today ~ * .row", text: /Oat milk.*\+6/m
    assert_equal 18, level(@milk, @fridge)
  end

  test "a scan while adding a delivery keeps the delivery going" do
    sign_in @crew_user
    get new_adjustment_path(**org, change: "add", return_to: "deliveries")
    assert_select "h1", "Add what came in"
    assert_select "[data-scan-mode=deliver] [data-controller=scan-head][data-scan-head-mode-value=deliver]"
    assert_select "input[type=hidden][name=return_to][value=deliveries]"
  end

  # ---- settings and setup ---------------------------------------------------------------

  test "any role but Owner can use the crew screens, built-in or custom" do
    sign_in @owner_user
    member_role = @org.role_for(:member)
    patch settings_role_path(member_role, **org), params: { role: { crew_screens: "1" } }
    assert member_role.reload.crew_screens?
    assert_equal Permissions::SYSTEM_ROLES["member"][:permissions].sort, member_role.permissions, "built-in permissions untouched"

    patch settings_role_path(@org.role_for(:owner), **org), params: { role: { crew_screens: "1" } }
    refute @org.role_for(:owner).crew_screens?

    post settings_roles_path(org), params: { role: { name: "Shift lead", permissions: %w[counts.perform counts.approve stock.adjust], crew_screens: "1" } }
    assert @org.roles.find_by!(name: "Shift lead").crew_screens?
    get settings_roles_path(org)
    assert_select ".badge-accent", text: "Crew screens", minimum: 3
  end

  test "cafés invite Crew by default and the invite says what crew screens are" do
    sign_in @owner_user
    get new_settings_invitation_path(org)
    assert_select "input[type=radio][name='invitation[role_id]'][checked][value=?]", @org.role_for(:crew).id.to_s
    assert_select "label span", text: /Uses the simple crew screens/

    other, other_user, = setup_org(use_case: "general")
    sign_in other_user
    get new_settings_invitation_path(script_name: "/o/#{other.slug}")
    assert_select "input[type=radio][name='invitation[role_id]'][checked][value=?]", other.role_for(:member).id.to_s
  end

  test "a café starts with its places, categories and use-by dates" do
    user = create_user
    sign_in user
    post organizations_path, params: { organization: { name: "Bean There", use_case: "cafe", starter: "1", currency: "CAD" } }
    created = Organization.find_by!(name: "Bean There")
    assert_equal [ "Bean There", "Back room", "Fridge", "Freezer", "Front counter" ], created.locations.order(:id).map(&:name)
    assert_equal [ "Bean There" ] * 4, created.locations.where.not(parent_id: nil).map { |place| place.parent.name }, "the café's own rooms are inside it"
    assert_includes created.categories.map(&:name), "Cups & lids"
    assert_equal %w[lots], created.features
  end

  test "with crew on the simple screens, new counts and schedules start blind" do
    sign_in @owner_user
    get new_stock_count_path(org)
    assert_select "input[type=checkbox][name='stock_count[blind]'][checked]"
    get new_count_template_path(org)
    assert_select "input[type=checkbox][name='count_template[blind]'][checked]"

    @crew.destroy!
    get new_stock_count_path(org)
    assert_select "input[type=checkbox][name='stock_count[blind]'][checked]", count: 0
  end

  # ---- the waste report -----------------------------------------------------------------

  test "the waste report adds up what was thrown out, by reason, at cost" do
    @milk.update!(cost: 4)
    sign_in @crew_user
    post waste_path(org), params: { item_id: @milk.id, location_id: @fridge.id, reason: "expired", quantity: "3", idempotency_key: SecureRandom.uuid }
    post waste_path(org), params: { item_id: @milk.id, location_id: @fridge.id, reason: "spilled", quantity: "1", idempotency_key: SecureRandom.uuid }
    get report_path("movements", **org, view: "waste")
    assert_response :forbidden, "crew don't see reports"

    sign_in @owner_user
    get report_path("movements", **org, view: "waste")
    assert_response :success
    assert_select "th", text: "Why"
    assert_match "Value written off", response.body
    assert_match "$16.00", response.body
    assert_match "No dates picked: showing the last 30 days", response.body
    assert_select "aside a[aria-current=page]", text: "Reports"
    assert_select "aside a[aria-current=page]", text: "Waste", count: 0
    get report_path("movements", **org, view: "waste", kind: "spilled")
    assert_select "td", text: "Expired", count: 0
    assert_select "td", text: "Spilled or dropped"
  end
end
