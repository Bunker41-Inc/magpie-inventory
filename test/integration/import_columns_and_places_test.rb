require "test_helper"

# A real spreadsheet (headers like "Qty On Hand" and "Reorder At", a Bin
# column naming bins built by hand inside the warehouse), from the simulated
# usability test (ADR-032).
class ImportColumnsAndPlacesTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
    @warehouse = create_location(@org, name: "Warehouse", kind: "warehouse")
    @a1 = create_location(@org, name: "Shelf A1", parent: @warehouse)
    @cage = create_location(@org, name: "Cage", parent: @warehouse)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def upload(csv)
    post imports_path(org), params: { file: Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: "stock.csv") }
    @org.imports.last
  end

  test "columns are matched by the words in them, and the description names items when there's no Name column" do
    assert_equal({ "0" => "sku", "1" => "name", "2" => "quantity", "3" => "location", "4" => "cost", "5" => "vendor", "6" => "min_quantity" },
                 Imports::Fields.auto_map([ "Part #", "Description", "Qty On Hand", "Bin", "Unit Cost", "Supplier", "Reorder At" ]).sort_by { |k, _| k.to_i }.to_h)
    assert_equal({ "0" => "name", "1" => "pack_quantity", "2" => "min_quantity", "3" => "reorder_quantity", "4" => "cost", "5" => "location" },
                 Imports::Fields.auto_map([ "Item", "Qty per case", "Min Qty", "Order Qty", "Cost each ($)", "Bin location" ]).sort_by { |k, _| k.to_i }.to_h)
    sortly = Imports::Fields.auto_map([ "Entry Name", "Sortly ID (SID)", "Quantity" ])
    assert_equal({ "0" => "name", "1" => "sku", "2" => "quantity" }, sortly, "exact Sortly headers still match")
  end

  test "a bin named on its own is the one already built inside the warehouse, and the preview says so" do
    import = upload("Part #,Description,Qty On Hand,Bin,Unit Cost,Supplier,Reorder At\nCAP-1,Capacitor 45/5,18,Shelf A1,14.20,Johnstone,6\nRFG-1,R-410A cylinder,8,Cage,189.00,Airgas,3\nPAD-1,Condenser pad,9,Floor,38.00,Filter Co,3\n")
    patch import_path(import, **org), params: { mapping: import.mapping, match_by: "sku" }
    get import_path(import, **org)
    assert_select "td", text: "Warehouse › Shelf A1"
    assert_select "td", text: "Warehouse › Floor (new)", message: "a new place goes inside the only site"
    assert_select "th", text: "Cost"
    assert_select "th", text: "Minimum"
    assert_select "th", text: "Vendor"

    perform_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal 18, level(@org.items.find_by!(sku: "CAP-1"), @a1)
    assert_equal 8, level(@org.items.find_by!(sku: "RFG-1"), @cage)
    assert_equal 1, @org.locations.where(name: "Shelf A1").count, "no second Shelf A1"
    floor = @org.locations.find_by!(name: "Floor")
    assert_equal "area", floor.kind, "a new place gets a type from its name, not Building"
    assert_equal @warehouse, floor.parent
    assert_equal 6, @org.items.find_by!(sku: "CAP-1").min_quantity
  end

  test "a name that could be two places is a problem for the row, not a guess" do
    create_location(@org, name: "Shelf A1", parent: create_location(@org, name: "Annex"))
    import = upload("Name,Quantity,Bin\nTape,4,Shelf A1\n")
    patch import_path(import, **org), params: { mapping: import.mapping }
    assert_equal 1, import.reload.error_count
    assert_match "could be more than one place", import.rows.sole.row_errors.join
  end

  test "a preview checked before items changed is checked again, and the done screen compares the stock with it" do
    import = travel_to(5.minutes.ago) do
      upload("Name,SKU,Quantity,Bin\nTape,T-1,4,Cage\nGlue,G-1,2,Cage\n").tap do |i|
        patch import_path(i, **org), params: { mapping: i.mapping, match_by: "sku", update_existing: "1", update_quantities: "1" }
      end
    end
    assert_equal %w[create create], import.rows.order(:row_number).map(&:action)

    tape = create_item(@org, name: "Tape", sku: "T-1")
    stock!(tape, @cage, 1)
    get import_path(import, **org)
    assert_equal %w[update create], import.reload.rows.order(:row_number).map(&:action), "Tape exists now"
    assert_equal [ "5.0", "3.0" ], import.totals.values_at("expected_quantity", "set_change"), "Tape is set from 1 to 4, and Glue adds 2"

    perform_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal "completed", import.reload.status
    get import_path(import, **org)
    assert_select "p", text: "Totals match the preview."
    assert_no_match "Download the rows with problems", response.body
  end

  test "place types are guessed from their names" do
    { "Van 1" => "vehicle", "Walk-in cooler" => "room", "Shelf A1" => "shelf", "Rack C" => "shelf", "Cage" => "bin",
      "Lincoln Elementary custodial closet" => "room", "Central warehouse" => "warehouse", "Store room" => "room", "the shop" => "building" }.each do |name, kind|
      assert_equal kind, Location.guess_kind(name), name
    end
    assert_equal "area", Location.guess_kind("Thing", parent: @warehouse)
    assert_equal "building", Location.guess_kind("Thing")
  end
end
