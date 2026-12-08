require "test_helper"

# Business types as presets and the buttons their crew Home shows (ADR-034,
# ADR-067), with the jobs they added: use stock on a job or for a service,
# kits, and restocking a van.
class IndustryPresetsTest < ActionDispatch::IntegrationTest
  def org_path(org) = { script_name: "/o/#{org.slug}" }

  def start(use_case, starter: "1")
    user = create_user
    sign_in user
    post organizations_path, params: { organization: { name: "Test #{use_case} #{SecureRandom.hex(2)}", use_case:, starter:, currency: "USD" } }
    org = Organization.order(:id).last
    [ org, user ]
  end

  # ---- presets ----------------------------------------------------------------------

  test "every business type sets up its places, categories, modules and frontline role" do
    expected = {
      "trades" => [ %w[checkouts], "Technician", [ "Shop", "Shelves", "Van 1", "Van 2" ] ],
      "construction" => [ %w[checkouts], "Field crew", [ "Yard", "Truck 1", "Job site" ] ],
      "auto_repair" => [ [], "Technician", [ "Shop", "Parts room", "Bays", "Paint booth" ] ],
      "salon_spa" => [ %w[lots], "Service staff", [ "Salon", "Back bar", "Retail shelf", "Storage" ] ],
      "apparel" => [ [], "Store staff", [ "Store", "Sales floor", "Stockroom" ] ],
      "warehouse" => [ %w[lots], "Floor staff", [ "Warehouse", "Receiving", "Aisle 1", "Shelf A", "Shelf B", "Shipping" ] ]
    }
    expected.each do |use_case, (features, crew_name, places)|
      org, = start(use_case)
      assert_equal features.sort, org.features.sort, use_case
      assert_equal crew_name, org.role_for(:crew).name, use_case
      assert_equal places, org.locations.order(:id).map(&:name), use_case
      assert org.categories.exists?, use_case unless use_case == "warehouse"
    end
  end

  test "the setup screen offers every business type" do
    sign_in create_user
    get new_organization_path
    Organizations::Presets::ALL.each_value { |preset| assert_select "label", text: /#{Regexp.escape(preset.label)}/ }
  end

  test "each business type gives its frontline staff their own buttons and words" do
    { "trades" => [ "Count", "Use on a job", "Restock my van", "Check out a tool", "Find an item" ],
      "salon_spa" => [ "Count", "Use for a service", "Log waste", "Delivery arrived", "Find an item" ],
      "apparel" => [ "Count", "Delivery arrived", "Move stock", "Damaged or missing", "Find an item" ],
      "warehouse" => [ "Count", "Delivery arrived", "Move stock", "Find an item" ] }.each do |use_case, tiles|
      org, = start(use_case)
      staff = create_user
      add_member(org, staff, "crew")
      sign_in staff
      get dashboard_path(org_path(org))
      assert_equal tiles, css_select("nav[aria-label='Everyday jobs'] a span.font-display").map(&:text), use_case
    end
  end

  test "Pick an order shows once pick lists are on" do
    org, = start("warehouse")
    staff = create_user
    add_member(org, staff, "crew")
    org.update!(features: org.features + %w[pick_lists])
    sign_in staff
    get dashboard_path(org_path(org))
    assert_equal [ "Count", "Pick an order" ], css_select("nav[aria-label='Everyday jobs'] a span.font-display").first(2).map(&:text)
  end

  test "crew buttons come from the business type, less what the person can't do, on any role with crew screens" do
    org, owner = start("cafe")
    sign_in owner
    get edit_settings_role_path(org.role_for(:crew), **org_path(org))
    assert_select "input[type=checkbox][name*=crew_jobs]", count: 0, message: "roles don't pick their own buttons"
    assert_select "label", text: /Their buttons come with your business type \(Café or coffee shop\): Count, Log waste, Delivery arrived, Move stock, and Find an item\./

    member_role = org.role_for(:member)
    patch settings_role_path(member_role, **org_path(org)), params: { role: { crew_screens: "1" } }
    assert member_role.reload.crew_screens?
    stocker = create_user
    add_member(org, stocker, "member")
    sign_in stocker
    get dashboard_path(org_path(org))
    assert_equal [ "Count", "Log waste", "Delivery arrived", "Move stock", "Find an item" ], css_select("nav[aria-label='Everyday jobs'] a span.font-display").map(&:text)

    sign_in owner
    post settings_roles_path(org_path(org)), params: { role: { name: "Counter", permissions: %w[counts.perform], crew_screens: "1" } }
    counter = create_user
    add_member(org, counter, org.roles.find_by!(name: "Counter").key)
    sign_in counter
    get dashboard_path(org_path(org))
    assert_equal [ "Count", "Find an item" ], css_select("nav[aria-label='Everyday jobs'] a span.font-display").map(&:text), "a button only for a job they can do"
    assert_equal [ "Home", "Counts", "Items" ], css_select("aside nav[aria-label=Primary] a").map { |a| a.text.squish }
  end

  test "the full app reaches Use stock, its kits and Restock where the business type does those jobs" do
    trades, = start("trades")
    get dashboard_path(org_path(trades))
    links = css_select("aside nav[aria-label=Primary] a").map { |a| [ a.text.squish, a["href"] ] }.to_h
    assert_equal usage_path(org_path(trades)), links["Use on a job"]
    assert_equal restock_path(org_path(trades)), links["Restock vans"]
    get usage_path(org_path(trades))
    assert_select "a[href=?]", kits_path(org_path(trades))

    general, = start("general")
    get dashboard_path(org_path(general))
    texts = css_select("aside nav[aria-label=Primary] a").map { |a| a.text.squish }
    assert_not_includes texts, "Use stock"
    assert_not_includes texts, "Restock vans"
  end

  test "shops write off damaged and missing stock, not waste" do
    org, owner = start("apparel")
    store = org.locations.find_by!(name: "Store")
    tee = create_item(org, name: "Tee")
    stock!(tee, store, 5)
    sign_in owner
    get waste_path(**org_path(org), item_id: tee.id)
    assert_select "h1", "Damaged or missing"
    assert_equal %w[damage loss], css_select("input[type=radio][name=reason]").map { |i| i["value"] }
    post waste_path(org_path(org)), params: { item_id: tee.id, location_id: store.id, reason: "loss", quantity: "1", idempotency_key: SecureRandom.uuid }
    assert_equal 4, level(tee, store)
    post waste_path(org_path(org)), params: { item_id: tee.id, location_id: store.id, reason: "made_wrong", quantity: "1", idempotency_key: SecureRandom.uuid }
    assert_response :unprocessable_content, "a café's reason isn't a shop's"
    get report_path("movements", **org_path(org), view: "waste")
    assert_select "td", text: "Lost"
  end

  # ---- use stock and kits -------------------------------------------------------------

  test "a technician types the job reference, uses parts on it, and brings back what wasn't used" do
    org, owner = start("trades")
    van = org.locations.find_by!(name: "Van 1")
    fitting = create_item(org, name: "1/2 in copper elbow", cost: 2)
    stock!(fitting, van, 20)
    tech = create_user
    add_member(org, tech, "crew")
    sign_in tech

    get usage_path(**org_path(org), item_id: fitting.id)
    assert_select "input#job_reference[maxlength='60']:not([value])"
    post usage_path(org_path(org)), params: { item_id: fitting.id, location_id: van.id, quantity: "6", job_reference: " RO  4512 ", idempotency_key: SecureRandom.uuid }
    assert_redirected_to usage_path(org_path(org))
    follow_redirect!
    assert_match "Used 6 ea of 1/2 in copper elbow on RO 4512.", response.body
    assert_select "section[aria-labelledby=usage-today] .row", text: /Used · RO 4512 · Van 1/
    assert_equal 14, level(fitting, van)
    used = StockMovement.where(item: fitting).order(:id).last
    assert_equal [ "usage", "RO 4512" ], [ used.reason, used.stock_transaction.job_reference ]
    get usage_path(**org_path(org), item_id: fitting.id)
    assert_select "input#job_reference[value='RO 4512']", 1, "kept for the next part today"

    post usage_path(org_path(org)), params: { item_id: fitting.id, location_id: van.id, quantity: "1", job_reference: "R" * 61, idempotency_key: SecureRandom.uuid }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Job reference is too long/
    assert_equal 14, level(fitting, van)

    post usage_path(org_path(org)), params: { item_id: fitting.id, location_id: van.id, quantity: "2", returned: "1", job_reference: "", idempotency_key: SecureRandom.uuid }
    follow_redirect!
    assert_match "2 ea of 1/2 in copper elbow brought back to Van 1.", response.body
    assert_equal 16, level(fitting, van)
    assert_select "section[aria-labelledby=usage-today] .row", 2
    assert_nil StockMovement.where(item: fitting).order(:id).last.stock_transaction.job_reference
    get usage_path(**org_path(org), item_id: fitting.id)
    assert_select "input#job_reference:not([value])", message: "cleared, so not filled in again"
  end

  test "using stock for a service doesn't ask for a job reference" do
    org, owner = start("salon_spa")
    colour = create_item(org, name: "Colour 6N")
    stock!(colour, org.locations.find_by!(name: "Back bar"), 50)
    sign_in owner
    get usage_path(**org_path(org), item_id: colour.id)
    assert_response :success
    assert_select "input#job_reference", count: 0
  end

  test "a business that already records job references is asked for one whatever its type" do
    org, owner = start("warehouse")
    part = create_item(org, name: "Hydraulic hose")
    bay = org.locations.first
    stock!(part, bay, 20)
    sign_in owner
    get usage_path(**org_path(org), item_id: part.id)
    assert_select "input#job_reference", count: 0
    post_stock(org, org.memberships.find_by!(user: owner), ledger_line(part, bay, -1, "usage"), job_reference: "WO-2201")
    get usage_path(**org_path(org), item_id: part.id)
    assert_select "input#job_reference", 1
  end

  test "kits: set up once, used in one tap, all or nothing" do
    org, owner = start("salon_spa")
    bar = org.locations.find_by!(name: "Back bar")
    ml = org.units.create!(name: "Millilitre", abbreviation: "ml", decimal_places: 0)
    colour = create_item(org, name: "Colour 6N", unit: ml)
    developer = create_item(org, name: "Developer 20 vol", unit: ml)
    stock!(colour, bar, 500)
    stock!(developer, bar, 1000)
    sign_in owner

    post kits_path(org_path(org)), params: { kit: { name: "Full colour", lines_attributes: { "0" => { item_id: colour.id, quantity: "60" }, "1" => { item_id: developer.id, quantity: "90" } } } }
    kit = org.kits.find_by!(name: "Full colour")
    assert_equal [ 60, 90 ], kit.lines.map { |l| l.quantity.to_i }

    get usage_path(org_path(org))
    assert_select "a[href=?]", usage_path(**org_path(org), kit_id: kit.id), text: "Full colour"
    post usage_path(org_path(org)), params: { kit_id: kit.id, location_id: bar.id, lines: { kit.lines.first.id => "75" }, idempotency_key: SecureRandom.uuid }
    follow_redirect!
    assert_match "Used Full colour.", response.body
    assert_equal [ 425, 910 ], [ level(colour, bar), level(developer, bar) ]

    stock!(developer, bar, -905)
    post usage_path(org_path(org)), params: { kit_id: kit.id, location_id: bar.id, idempotency_key: SecureRandom.uuid }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Developer 20 vol/
    assert_equal 425, level(colour, bar), "nothing used when one line can't be"
  end

  test "a kit needs items once each, from this organization, without serial numbers" do
    org, owner = start("auto_repair")
    pads = create_item(org, name: "Brake pads")
    sign_in owner
    post kits_path(org_path(org)), params: { kit: { name: "Brake job", lines_attributes: { "0" => { item_id: pads.id, quantity: "1" }, "1" => { item_id: pads.id, quantity: "1" } } } }
    assert_response :unprocessable_content
    assert_match "Each item can be in a kit once", response.body

    other, = setup_org
    stranger = create_item(other, name: "Not ours")
    post kits_path(org_path(org)), params: { kit: { name: "Brake job", lines_attributes: { "0" => { item_id: stranger.id, quantity: "1" } } } }
    assert_response :not_found
  end

  # ---- restock ------------------------------------------------------------------------

  test "restock my van: what's below its minimums, moved from where there's spare" do
    org, = start("trades")
    shop = org.locations.find_by!(name: "Shop")
    van = org.locations.find_by!(name: "Van 1")
    elbow = create_item(org, name: "Elbow")
    tape = create_item(org, name: "Thread tape")
    stock!(elbow, shop, 50)
    stock!(elbow, van, 2)
    org.reorder_levels.create!(item: elbow, location: van, min_quantity: 10)
    org.reorder_levels.create!(item: tape, location: van, min_quantity: 3)
    tech = create_user
    add_member(org, tech, "crew")
    sign_in tech

    get restock_path(org_path(org))
    assert_select "h1", "Restock my van"
    assert_select ".row", text: /Elbow.*Has 2 ea, minimum 10.*Move 8 ea.*from Shop/m
    assert_select ".row", text: /Thread tape.*None spare/m
    post restock_path(org_path(org)), params: { item_id: elbow.id, location_id: van.id, quantity: "8", idempotency_key: SecureRandom.uuid }
    follow_redirect!
    assert_match "Moved 8 ea Elbow to Van 1.", response.body
    assert_equal [ 42, 10 ], [ level(elbow, shop), level(elbow, van) ]
  end
end
