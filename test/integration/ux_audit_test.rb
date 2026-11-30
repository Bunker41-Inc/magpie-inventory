require "test_helper"

# Behaviour behind the UX audit fixes (2026-11-25): things that broke or misled
# at the size of a large account, beyond layout.
class UxAuditTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org(time_zone: "America/Toronto")
    @org.update!(features: %w[jobs lots serials])
    @shop = create_location(@org, name: "Shop")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "the item picker's search can leave out items tracked by lot or serial number" do
    create_item(@org, name: "Widget plain")
    create_item(@org, name: "Widget serial", serialized: true)
    create_item(@org, name: "Widget lot", track_lots: true)
    get search_path(**org, q: "widget", format: :json)
    assert_equal 3, response.parsed_body["items"].size
    get search_path(**org, q: "widget", untracked: 1, format: :json)
    assert_equal [ "Widget plain" ], response.parsed_body["items"].map { |i| i["name"] }
  end

  test "Count this item works for any item, not just the first 500" do
    item = create_item(@org, name: "Zz last part")
    get new_stock_count_path(**org, scope_kind: "items", item_ids: [ item.id ])
    assert_select "input[type=checkbox][name='stock_count[item_ids][]'][value=?][checked]", item.id.to_s
    assert_select "input[role=combobox][aria-label='Add an item to count']"
  end

  test "Low or out of stock lists both, as the dashboard's Needs attention does" do
    low = create_item(@org, name: "Low thing", min_quantity: 5)
    stock!(low, @shop, 2, actor: @owner)
    create_item(@org, name: "Out thing", min_quantity: 5)
    fine = create_item(@org, name: "Fine thing", min_quantity: 1)
    stock!(fine, @shop, 9, actor: @owner)
    get items_path(**org, stock: "at_risk", view: "list")
    assert_match "Low thing", response.body
    assert_match "Out thing", response.body
    assert_no_match "Fine thing", response.body
    assert_match "Showing: Low or out of stock", response.body
  end

  test "a time zone saved from the browser shows as chosen, so saving settings keeps it" do
    get settings_organization_path(**org)
    assert_select "select[name='organization[time_zone]'] option[selected][value='America/Toronto']"
  end

  test "help headings render as headings even with the text right under them" do
    html = SimpleMarkdown.render("## Start a count\nOn **Home**, tap Start.\n\nMore")
    assert_includes html, %(<h2 id="start-a-count"><a href="#start-a-count" class="guide-heading-link"><span class="guide-num">1</span> Start a count</a></h2>)
    assert_includes html, "<p>On <strong>Home</strong>, tap Start.</p>"
  end

  test "pages of rows worked out in Ruby" do
    page = Paginator.new((1..250).to_a, page: 2, per: 100)
    assert_equal (101..200).to_a, page.records
    assert page.next?
    assert page.prev?
  end

  test "moving a lot-tracked item moves the lot that was chosen" do
    oil = create_item(@org, name: "Oil", track_lots: true)
    van = create_location(@org, name: "Van")
    old, fresh = [ [ "A", 1.month ], [ "B", 1.year ] ].map do |number, life|
      oil.lots.create!(organization: @org, number:, expires_on: life.from_now.to_date).tap { |lot| post_stock(@org, @owner, ledger_line(oil, @shop, 10, "initial", lot:)) }
    end
    get new_transfer_path(**org, item_id: oil.id, from_location_id: @shop.id)
    assert_select "select[name=lot_id] option[selected][value=?]", old.id.to_s
    assert_select "select[name=from_location_id] option", count: 1 # one entry per location, not per lot
    post transfers_path(**org, item_id: oil.id), params: { idempotency_key: "m1", from_location_id: @shop.id, to_location_id: van.id, lot_id: fresh.id,
                                                          transfer: { quantity: "3" } }
    assert_equal 7, level(oil, @shop, lot: fresh)
    assert_equal 10, level(oil, @shop, lot: old)
    assert_equal 3, level(oil, van, lot: fresh)
  end

  test "Update stock offers in-stock serial numbers when removing, and a box when adding" do
    radio = create_item(@org, name: "Radio", item_type: "equipment", serialized: true)
    unit = radio.item_units.create!(organization: @org, serial_number: "R-1", status: "retired")
    post_stock(@org, @owner, ledger_line(radio, @shop, 1, "initial", item_unit: unit))
    get new_adjustment_path(**org, item_id: radio.id, location_id: @shop.id)
    assert_select "[data-modes=remove][hidden] input[name='unit_ids[]'][disabled]"
    assert_select "[data-modes=add]:not([hidden]) textarea[name='adjustment[serial_numbers]']:not([disabled])"
  end

  test "valuation and locations reports name the full path and count what's inside a location" do
    aisle = create_location(@org, name: "Aisle 1", parent: @shop)
    shelf = create_location(@org, name: "Shelf A", parent: aisle)
    bolt = create_item(@org, name: "Bolt", cost: "2.00")
    stock!(bolt, shelf, 5, actor: @owner)
    get report_path("valuation", **org)
    assert_match "Shop › Aisle 1 › Shelf A", response.body
    rows = Reports::LocationSummary.new(organization: @org, membership: @owner).rows
    assert_equal 5, rows.find { |r| r[:location] == "Shop" }[:quantity], "the parent counts its shelves"
  end

  test "reserving without choosing an item says so instead of failing" do
    job = @org.jobs.create!(name: "Bridge")
    post job_reservations_path(job, **org), params: { item_id: "", location_id: @shop.id, quantity: "2" }
    assert_redirected_to job_path(job, **org)
    assert_equal "Choose an item to reserve.", flash[:alert]
  end

  test "a hidden custom field can be shown again" do
    field = @org.custom_field_definitions.create!(name: "Colour", field_type: "text")
    delete settings_custom_field_path(field, **org)
    assert field.reload.archived?
    patch restore_settings_custom_field_path(field, **org)
    assert_not field.reload.archived?
  end

  test "data tables swipe on phones with their identifying column pinned, every column kept" do
    radio = create_item(@org, name: "Radio", item_type: "equipment", serialized: true)
    radio.item_units.create!(organization: @org, serial_number: "R-1", status: "retired", condition: "good")
    get item_serials_path(radio, **org)
    assert_select "[data-controller=table-scroll] [data-table-scroll-target=box][role=region] table" do
      assert_select "thead th.pinned", text: "Serial"
      assert_select "tbody td.pinned", text: "R-1"
      assert_select "thead th:not(.hidden)", text: "Condition" # shown by swiping, not dropped on phones
    end
    assert_select "[data-table-scroll-target=hint][hidden]", text: /Swipe the table left/ # until the table overflows
  end

  test "Needs attention gives the real number of alerts, a page at a time" do
    60.times { |i| Alerts::Evaluator.open!(@org, kind: "low_stock", key: "test:#{i}", title: "Alert #{i}") }
    get notifications_path(**org, tab: "attention")
    assert_match "Needs attention (60)", response.body
    assert_select "nav[aria-label=Pagination] a[rel=next]"
  end
end
