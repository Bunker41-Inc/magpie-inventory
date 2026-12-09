require "test_helper"

# Bringing a business into Magpie from a spreadsheet, from a hands-on audit: a new café owner on a phone with a
# list that says Where, carton and sleeve, and a parts-room manager with Mfr Part #, Min and Max.
class BringingItInTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Rosa Delgado")
    @org = Organizations::Setup.call(user: @user, name: "Bean There Café", use_case: "cafe", starter: false)
    @cafe = @org.locations.find_by!(name: "Bean There Café")
    @fridge, @freezer, @back, @counter = [ "Fridge", "Freezer", "Back room", "Front counter" ].map { |name| create_location(@org, name:, parent: @cafe) }
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def upload(file = "cafe_stock.csv", csv: nil)
    file = csv ? Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: "stock.csv") : fixture_file_upload(file, "text/csv")
    post imports_path(org), params: { file: }
    @org.imports.last
  end

  def check(import, **options)
    patch import_path(import, **org), params: { mapping: import.mapping, default_location_id: @cafe.id, match_by: "sku", **options }
    import.reload
  end

  def fields(import) = import.mapping.transform_keys { |index| import.headers[index.to_i] }

  test "a Where column of the café's own places is the location, and the preview says where everything goes" do
    import = upload
    assert_equal "location", fields(import)["Where"], "matched by its header"
    assert_equal "barcode", fields(import)["UPC"]

    check(import)
    get import_path(import, **org)
    assert_select "p", text: "Where it goes: 12 rows → Bean There Café › Fridge (2), Back room (6), Front counter (2), Freezer (1), Walk-in cooler (new, 1)"
    assert_select "td", text: "Bean There Café › Walk-in cooler (new)"

    perform_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal "completed", import.reload.status
    assert_equal @cafe, @org.locations.find_by!(name: "Walk-in cooler").parent, "made inside the café, not beside it"
    assert_equal 8, level(@org.items.find_by!(name: "Whole milk 2L"), @fridge)
  end

  test "columns are matched by what's in them when the header says nothing" do
    places = [ "Fridge", "Back room", "Front counter", "Bean There Café" ]
    rows = [ [ "Milk", "Fridge", "068700011245", "FS1022" ], [ "Beans", "Back room", "012345678905", "AW46-P" ], [ "Syrup", "Front counter > Shelf 2", "", "BD-25" ] ]
    mapping = Imports::Fields.auto_map([ "Item", "Station", "Product ID", "Ref #" ], rows:, place_names: places)
    assert_equal({ "0" => "name", "1" => "location", "2" => "barcode", "3" => "part_numbers" }, mapping)

    assert_equal({ "0" => "name" }, Imports::Fields.auto_map([ "Item", "Station" ], rows: [ [ "Milk", "Monday" ], [ "Beans", "Tuesday" ] ], place_names: places),
                 "words that aren't places stay on Ignore")
    assert_equal({ "0" => "name" }, Imports::Fields.auto_map([ "Item", "Lot #" ], rows: [ [ "Milk", "L2201" ] ]), "a lot number isn't a part number")
  end

  test "units: other ways of writing Each and Gallon, sleeves with a count as packs, and new units listed before they're made" do
    import = upload
    check(import)
    get import_path(import, **org)
    assert_select "th", text: "Unit"
    assert_select "p", text: "New units: Bag, Bottle, Carton, Case, and Tub (whole numbers). They're added to Units of measure."
    assert_select "p", text: /Packs: 12oz hot cups \(sleeve of 50\) come in a sleeve of 50 and 12oz lids \(sleeve of 100\) in a sleeve of 100/
    cups = import.rows.find_by(row_number: 8)
    assert_equal [ "700.0", "14.0", "Each", "Sleeve", "0.124" ], cups.parsed.values_at("quantity", "file_quantity", "unit_name", "pack_name", "cost")
    assert_select "label", text: /Count what comes in sleeves, cases and boxes one by one/

    perform_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal "completed", import.reload.status
    cups = @org.items.find_by!(name: "12oz hot cups (sleeve of 50)")
    assert_equal [ "Each", 700, 500, 0.124 ], [ cups.unit.name, level(cups, @back), cups.min_quantity, cups.cost ]
    assert_equal [ [ "Sleeve", 50 ] ], cups.item_packs.map { |p| [ p.name, p.quantity ] }
    assert_equal "Each", @org.items.find_by!(name: "Croissants (frozen)").unit.name
    assert_equal 2, level(@org.items.find_by!(name: "Napkins"), @back), "“2 cases” is 2 cases"
    new_units = @org.units.where.not(name: Unit::DEFAULTS.pluck(:name)).order(:name).pluck(:name, :decimal_places)
    assert_equal [ [ "Bag", 0 ], [ "Bottle", 0 ], [ "Carton", 0 ], [ "Case", 0 ], [ "Tub", 0 ] ], new_units, "only the units the preview listed, in whole numbers"

    # Turned off, a sleeve is a unit of its own.
    other = upload(csv: "Name,Qty,Unit\nLids (sleeve of 100),3,sleeve\n")
    check(other, packs_from_units: "0")
    assert_equal [ "3.0", "Sleeve", true ], other.rows.sole.parsed.values_at("quantity", "unit_name", "unit_new")
  end

  test "a quantity with more decimal places than its unit allows is a problem, and a new unit allows the file's fractions" do
    import = upload(csv: "Name,Qty,Unit\nCroissants,2.5,each\nFlour,2.5,bag\nSugar,1.25,bag\nMilk,1.5,L\n")
    check(import)
    rows = import.rows.order(:row_number).to_a
    assert_match "isn't a whole number, and Each counts whole ones", rows[0].row_errors.join
    assert_empty rows[1].row_errors
    assert_equal "Liter", rows[3].parsed["unit_name"], "L is the organization's Liter"
    assert_equal [ { "name" => "Bag", "abbreviation" => "bag", "decimal_places" => 2, "rows" => 2 } ], import.totals["new_units"]
  end

  test "the preview's numbers say what will happen to items that already exist" do
    milk = create_item(@org, name: "Whole milk 2L", unit: @org.units.find_by!(name: "Each"))
    stock!(milk, @fridge, 5)
    import = upload
    check(import)
    get import_path(import, **org)
    assert_equal [ 11, 0, 1 ], import.totals.values_at("new_items", "updated_items", "skipped_rows")
    assert_select ".card", text: /Rows skipped\s*1/
    assert_select ".card", text: /Stock to add\s*1,681/
    assert_equal 8 + 10 + 6 + 2 + 5 + 4 + 700 + 900 + 48 + 3 + 1 + 2 - 8, import.totals["add_quantity"].to_d, "the skipped row's 8 isn't counted"

    check(import, update_existing: "1")
    get import_path(import, **org)
    assert_equal 1, import.totals["kept_rows"]
    assert_select "td span", text: "Kept"
    assert_select "p", text: /1 row of items that already exist keep the stock they have/

    check(import, update_existing: "1", update_quantities: "1")
    assert_equal [ 1, "3.0" ], import.totals.values_at("set_rows", "set_change")
    get import_path(import, **org)
    assert_select "td span", text: "now 5"
    perform_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal 8, level(milk, @fridge)
    get import_path(import, **org)
    assert_select "p", text: "Totals match the preview."
  end

  test "a parts list: Mfr Part # to the team's OEM field, Min and Max to a minimum and usually reorder, PC and GAL, and paths" do
    owner, = setup_org
    kestrel = owner
    sign_in kestrel.memberships.sole.user
    oem = kestrel.custom_field_definitions.create!(name: "OEM part number", field_type: "text")
    stores = create_location(kestrel, name: "Heavy Diesel Stores", kind: "warehouse")
    shop = create_location(kestrel, name: "Heavy Diesel Shop", kind: "building")
    aisle3 = create_location(kestrel, name: "Aisle 03", parent: stores)
    shelf_b = create_location(kestrel, name: "Shelf B", parent: aisle3)
    aisle7 = create_location(kestrel, name: "Aisle 07", parent: stores)
    shelf_a = create_location(kestrel, name: "Shelf A", parent: aisle7)
    create_location(kestrel, name: "Aisle 07", parent: shop)
    kestrel.units.create!(name: "Each", abbreviation: "ea", decimal_places: 0)
    @org = kestrel

    import = upload("parts_room.csv")
    assert_equal({ "Part #" => "sku", "Description" => "name", "Mfr Part #" => "custom:#{oem.id}", "Bin" => "location", "Qty On Hand" => "quantity",
                   "UOM" => "unit", "Min" => "min_quantity", "Max" => "max_quantity", "Unit Cost" => "cost", "Supersedes" => "part_numbers" }, fields(import))

    patch import_path(import, **org), params: { mapping: import.mapping, default_location_id: stores.id }
    import.reload
    assert_equal 0, import.error_count, import.rows.flat_map(&:row_errors).inspect
    get import_path(import, **org)
    assert_select "th", text: "Usually reorder"
    assert_select "p", text: /New units: Kit and Pail \(whole numbers\); Gallon \(2 decimal places\)/
    labels = import.rows.order(:row_number).map { |r| r.parsed["location_label"] }
    assert_equal [ "Heavy Diesel Stores › Aisle 03 › Shelf B", "Heavy Diesel Stores › Aisle 07 › Shelf A", "Heavy Diesel Stores › Aisle 07 › Shelf A",
                   "Heavy Diesel Stores › Aisle 07 › Shelf C (new)", "Heavy Diesel Stores › Aisle 12 › Shelf F (new)" ], labels,
                 "Aisle 07 with a Shelf A is the one in the stores; new aisles go in the site quantities are put in"

    perform_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal "completed", import.reload.status
    filter = kestrel.items.find_by!(sku: "HD200001")
    assert_equal [ 6, 18, "Each", [ "FS1000" ], "FS1022" ], [ filter.min_quantity, filter.reorder_quantity, filter.unit.name, filter.part_numbers, filter.custom_fields[oem.key] ]
    assert_equal 12, level(filter, shelf_b)
    assert_equal 9, level(kestrel.items.find_by!(sku: "HD200002"), shelf_a)
    assert_equal [ "Gallon", 2 ], kestrel.items.find_by!(sku: "HD200003").unit.then { |u| [ u.name, u.decimal_places ] }
    assert_equal "Each", kestrel.items.find_by!(sku: "HD200004").unit.name
    assert_equal 1, kestrel.locations.where(name: "Aisle 07", parent: stores).count
  end

  test "without a custom field for it, a maker's part number joins the other part numbers" do
    mapping = Imports::Fields.auto_map([ "Part #", "Description", "Mfr Part #", "Supersedes" ])
    assert_equal({ "0" => "sku", "1" => "name", "2" => "part_numbers", "3" => "part_numbers" }, mapping)
    import = upload(csv: "Part #,Description,Mfr Part #,Supersedes\nHD1,Filter,FS1022,FS1000\n")
    check(import)
    assert_equal [ "FS1022", "FS1000" ], import.rows.sole.parsed["part_numbers"]
  end

  test "an import nobody has picked up says it's waiting, and what to check on a copy you run yourself" do
    import = upload(csv: "Name,Qty\nTape,4\n")
    check(import)
    import.update_columns(status: "importing", updated_at: 1.minute.ago)
    get import_path(import, **org)
    assert_select "p", text: /Importing… 0%/

    import.update_columns(updated_at: 3.minutes.ago)
    get import_path(import, **org)
    assert_select "p", text: "Waiting to start"
    assert_select "[role=status]", text: /It's queued/
    assert_select "[role=status] a", text: "let us know"

    ENV["PUBLIC_SITE"] = "0"
    get import_path(import, **org)
    assert_select "[role=status]", text: /On a copy you run yourself.*bin\/jobs/m
  ensure
    ENV.delete("PUBLIC_SITE")
  end

  test "a new place stays beside the business when its name says it's a place of its own" do
    import = upload(csv: "Name,Qty,Location\nTape,4,Van 2\nGlue,2,Downtown store\nRags,3,Mop closet\n")
    check(import)
    assert_equal [ "Van 2 (new)", "Downtown store (new)", "Bean There Café › Mop closet (new)" ], import.rows.order(:row_number).map { |r| r.parsed["location_label"] }
  end
end
