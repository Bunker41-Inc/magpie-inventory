require "test_helper"

# Finding things fast (ADR-073): how many match and where, any number on an item, misspellings, the item pickers,
# duplicates on Add item, places in order and named by their path, whole names, and ranges of places.
class FindingThingsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
    @org.update!(features: @org.features | %w[checkouts])
    @stores = create_location(@org, name: "Stores")
    @aisle1 = create_location(@org, name: "Aisle 01", parent: @stores)
    @aisle2 = create_location(@org, name: "Aisle 02", parent: @stores)
    @shelf1 = create_location(@org, name: "Shelf A", parent: @aisle1)
    @shelf2 = create_location(@org, name: "Shelf A", parent: @aisle2)
    @van = create_location(@org, name: "Van 2", kind: "vehicle")
    oem = @org.custom_field_definitions.create!(name: "OEM number", field_type: "text")
    @filter = create_item(@org, name: "Oil filter, bypass spin-on (LF-11355)", sku: "OF-200", part_numbers: [ "P-554004" ], custom_fields: { oem.key => "7039593" })
    @bearing = create_item(@org, name: "Bearing 6203-2RS", sku: "BRG-6203")
    stock!(@filter, @shelf1, 39)
    stock!(@filter, @van, 4)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  # ---- the search page -------------------------------------------------------------------

  test "the search page says how many match and links to all of them in Items" do
    34.times { |n| create_item(@org, name: "Oil filter cartridge #{n + 1}") }
    get search_path(**org, q: "oil filter")
    assert_select "[role=status]", text: "35 matches"
    assert_select "section[aria-labelledby=search-items] .row-link", count: 30
    assert_select "a[href=?]", items_path(**org, q: "oil filter"), text: /See all 35 in Items/

    get items_path(**org, q: "oil filter")
    assert_match "Oil filter cartridge 34", response.body
  end

  test "each result says how much there is and where most of it is" do
    get search_path(**org, q: "lf11355")
    assert_select ".row-link", text: /Oil filter, bypass spin-on \(LF-11355\).*39 in Aisle 01 › Shelf A · 1 more place.*43 ea/m
    assert_select "a[href=?]", items_path(**org, q: "lf11355"), { count: 0 }, "all of them are shown"
  end

  test "someone kept to some places sees where it is among those" do
    crew = create_user
    add_member(@org, crew, "member", locations: [ @van ])
    sign_in crew
    get search_path(**org, q: "7039593")
    assert_select ".row-link", text: /4 in Van 2/
    assert_no_match "Shelf A", response.body
  end

  test "custom field values and other part numbers are found" do
    get search_path(**org, q: "7039593")
    assert_select ".row-link", text: /Oil filter, bypass spin-on/
    get search_path(**org, q: "p554004")
    assert_select ".row-link", text: /Oil filter, bypass spin-on/
  end

  test "a misspelling is corrected, and the page says so" do
    get search_path(**org, q: "oil filtr")
    assert_match "Showing <strong class=\"text-ink font-medium\">“oil filter”</strong> instead", response.body
    assert_select ".row-link", text: /Oil filter, bypass spin-on/

    get items_path(**org, q: "oil filtr")
    assert_match "“oil filter”", response.body
    assert_match "Oil filter, bypass spin-on", response.body
  end

  test "with nothing found, the nearest names come before adding it as a new item" do
    get search_path(**org, q: "Baering 6203 2RZ")
    assert_select "a[href=?]", item_path(@bearing, **org), text: "Bearing 6203-2RS"
    body = response.body
    assert_operator body.index("Did you mean"), :<, body.index("as a new item")
  end

  test "a search page of thirty results takes the same queries as one of three" do
    counts = { "grease" => 3, "lubricant" => 40 }.map do |word, n|
      n.times { |i| stock!(create_item(@org, name: "#{word.capitalize} cartridge #{i}", sku: "#{word}-#{i}"), i.even? ? @shelf1 : @van, 5) }
      get search_path(**org, q: word) # anything a first visit looks up once
      queries = 0
      counter = ->(*, payload) { queries += 1 unless payload[:name] == "SCHEMA" } # those answered from the query cache too
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get search_path(**org, q: word) }
      assert_response :success
      queries
    end
    assert_operator counts.first, :>, 10, "the page's own queries are counted"
    assert_equal counts.first, counts.last, "no query for each result"
  end

  test "the item picker's options: what was corrected, or the nearest names" do
    get search_path(**org, q: "oil filtr", format: :json)
    json = response.parsed_body
    assert_equal "oil filter", json["corrected"]
    assert_equal [ @filter.name ], json["items"].map { |i| i["name"] }

    get search_path(**org, q: "Baering 6203 2RZ", format: :json)
    json = response.parsed_body
    assert json["suggested"]
    assert_equal [ @bearing.name ], json["items"].map { |i| i["name"] }
  end

  # ---- the item pickers ------------------------------------------------------------------

  test "Use, Waste, Move, Update stock and Check out search the same way" do
    [ usage_path(**org, q: "oil filtr"), waste_path(**org, q: "oil filtr"), new_transfer_path(**org, q: "oil filtr"),
      new_adjustment_path(**org, q: "oil filtr"), new_checkout_path(**org, q: "oil filtr") ].each do |path|
      get path
      assert_response :success
      assert_match "Showing <strong class=\"text-ink font-medium\">“oil filter”</strong> instead", response.body, path
      assert_select "a.row-link span.break-words", text: @filter.name
    end
  end

  test "Check out's search box finds items" do
    get new_checkout_path(**org, q: "7039593")
    assert_select "a.row-link[href*='item_id=#{@filter.id}']", text: /Oil filter, bypass spin-on/
  end

  test "a picker with nothing found offers the nearest names" do
    get usage_path(**org, q: "Baering 6203 2RZ")
    assert_match "Did you mean", response.body
    assert_select "a.row-link[href*='item_id=#{@bearing.id}']"
  end

  test "long names are shown whole in search results, pickers and the phone list" do
    long = create_item(@org, name: "Hydraulic hose assembly, 1/2 in x 36 in, JIC female swivel both ends (HY-1234-36)")
    get search_path(**org, q: "HY-1234")
    assert_select ".row-link span.break-words", text: long.name
    assert_select ".row-link .line-clamp-2, .row-link .truncate.font-medium", count: 0
    get usage_path(**org, q: "HY-1234")
    assert_select ".row-link .line-clamp-2", count: 0
    get items_path(**org, q: "HY-1234")
    assert_select ".md\\:hidden .row-link .line-clamp-2", count: 0
    assert_select ".md\\:hidden span.break-words", text: long.name
  end

  # ---- duplicates on Add item ------------------------------------------------------------

  test "Add item warns of an item already kept, with what's there and where" do
    get duplicates_items_path(**org, name: "oil filter bypass spin on (lf-11355)")
    assert_match "Already have <strong class=\"font-semibold\">Oil filter, bypass spin-on (LF-11355)</strong>", response.body
    assert_match "39 ea in Aisle 01 › Shelf A and 1 more place", response.body
    assert_select "a[href=?]", item_path(@filter, **org), text: "open it"
    assert_match "Saving still adds a new item.", response.body
  end

  test "the warning matches a SKU, a part number however it's written, a barcode, or a code in the name" do
    @bearing.item_barcodes.create!(organization: @org, value: "0123456789012")
    {
      { sku: "of-200" } => [ @filter, "Same SKU" ], { part_numbers: "XX-1, P 554004" } => [ @filter, "Same part number P 554004" ],
      { vendor_sku: "7039593" } => [ @filter, "Same part number 7039593" ], { name: "Spin-on filter (LF11355)" } => [ @filter, "Same part number LF11355" ],
      { barcode: "0123456789012" } => [ @bearing, "Same barcode" ]
    }.each do |fields, (item, reason)|
      get duplicates_items_path(**org, **fields)
      assert_match item.name, response.body, fields.inspect
      assert_match reason, response.body, fields.inspect
    end
  end

  test "nothing is said for a new item, or for another business's" do
    other, = setup_org
    create_item(other, name: "Wiper blade 22 in", sku: "WB-22")
    get duplicates_items_path(**org, name: "Wiper blade 22 in", sku: "WB-22")
    assert_equal "", response.body.strip
    get duplicates_items_path(**org, name: "Oil")
    assert_equal "", response.body.strip, "a name only starting the same isn't a duplicate"
  end

  test "Add item checks as it's filled in, and saving a second one still works" do
    get new_item_path(**org)
    assert_select "form[data-controller~=duplicate-check][data-duplicate-check-url-value=?]", duplicates_items_path(**org)
    assert_select "#duplicate-warning[aria-live=polite]"
    assert_difference -> { @org.items.count } do
      post items_path(**org), params: { item: { name: "Oil filter, bypass spin-on (LF-11355)" }, idempotency_key: SecureRandom.uuid }
    end
  end

  # ---- places ----------------------------------------------------------------------------

  test "places to choose from go in a tree, numbers counting up, by their whole path" do
    create_location(@org, name: "Aisle 10", parent: @stores)
    create_location(@org, name: "Aisle 9", parent: @stores)
    get new_item_path(**org)
    options = css_select("select#location_id option").map(&:text).reject(&:empty?)
    assert_equal [ "Stores", "Stores › Aisle 01", "Stores › Aisle 01 › Shelf A", "Stores › Aisle 02", "Stores › Aisle 02 › Shelf A",
                   "Stores › Aisle 9", "Stores › Aisle 10", "Van 2" ], options.reject { |o| o.start_with?("Choose") }
  end

  test "a place named alone in a message is named by enough of its path to tell it apart" do
    post transfers_path(**org, item_id: @filter.id, from_location_id: @shelf1.id, to_location_id: @shelf2.id),
         params: { transfer: { quantity: "2" }, idempotency_key: SecureRandom.uuid }
    follow_redirect!
    assert_match "Moved 2 ea of Oil filter, bypass spin-on (LF-11355) from Aisle 01 › Shelf A to Aisle 02 › Shelf A.", response.body

    get new_transfer_path(**org, item_id: @filter.id)
    assert_select "select#from_location_id option", text: "Aisle 01 › Shelf A · 37 ea"
    assert_select "#from-location-path", text: "Stores › Aisle 01 › Shelf A"
  end

  test "a range under Adding several adds one place for each" do
    assert_difference -> { @org.locations.count }, 12 do
      post locations_path(**org), params: { location: { name: "", parent_id: @aisle1.id, kind: "bin" }, names: "Bin 1-12", kind_chosen: "1" }
    end
    follow_redirect!
    assert_match "12 locations added inside Aisle 01.", response.body
    assert_equal (1..12).map { |n| "Bin #{n}" }, @aisle1.children.ordered.where("name LIKE 'Bin%'").pluck(:name)
  end

  test "too many places at once adds none and says how many it would be" do
    assert_no_difference -> { @org.locations.count } do
      post locations_path(**org), params: { location: { name: "", parent_id: @aisle1.id }, names: "Bin 1-500" }
    end
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: "That's 500 places. Add up to 200 at a time."
  end

  # ---- offline ---------------------------------------------------------------------------

  test "the device's copy of the items carries the numbers search finds them by" do
    get "/o/#{@org.slug}/offline/catalog"
    item = response.parsed_body["items"].find { |i| i["id"] == @filter.id }
    assert_includes item["search_text"], "P-554004"
    assert_includes item["search_text"], "7039593"
  end
end
