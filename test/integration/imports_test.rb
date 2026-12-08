require "test_helper"

class ImportsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "Sortly export: auto-mapped, validated, imported once, with totals verified" do
    post imports_path(org), params: { file: fixture_file_upload("sortly_export.csv", "text/csv") }
    import = @org.imports.sole
    assert_redirected_to import_path(import, **org)
    assert_equal "sortly", import.source
    assert_equal({ "0" => "name", "1" => "sku", "2" => "quantity", "3" => "unit", "4" => "min_quantity", "5" => "price", "6" => "notes",
                   "7" => "tags", "8" => "barcode", "9" => "location", "10" => "location_level_1" }, import.mapping)
    get import_path(import, **org)
    assert_response :success

    patch import_path(import, **org), params: { mapping: import.mapping, match_by: "sku" }
    import.reload
    assert_equal "validated", import.status
    assert_equal 3, import.valid_count
    assert_equal 2, import.error_count
    assert_equal "28", Quantity.to_api(import.totals["file_quantity"])

    perform_enqueued_jobs { post start_import_path(import, **org) }
    import.reload
    assert_equal "completed", import.status
    assert_equal 2, import.created_count
    drill = @org.items.find_by!(sku: "SDR001")
    assert_equal 4, drill.quantity_on_hand
    assert_equal [ "Shop › Shelf A", "Truck 1" ].sort, drill.stock_levels.map { |l| l.location.path_name }.sort
    assert_equal [ "0885911612617" ], drill.barcode_values
    assert_equal "28", Quantity.to_api(import.totals["imported_quantity"])

    # Running the job again changes nothing.
    import.update_columns(status: "importing")
    Imports::Run.call(import)
    assert_equal 4, drill.reload.quantity_on_hand
    assert_equal 2, @org.items.count

    get errors_import_path(import, **org)
    assert_match "Name is missing", response.body
    assert_match "isn't a number", response.body
  end

  test "existing items are skipped unless updates are allowed" do
    create_item(@org, name: "Safety glasses", sku: "SDR002")
    post imports_path(org), params: { file: fixture_file_upload("sortly_export.csv", "text/csv") }
    import = @org.imports.sole
    patch import_path(import, **org), params: { mapping: import.mapping }
    assert_includes import.rows.where(status: "skipped").pluck(:parsed).map { |p| p["sku"] }, "SDR002"
  end

  test "xlsx files and the template work; viewers can't import" do
    get import_template_path(org)
    assert_match "Name,SKU,Quantity", response.body

    package = Axlsx::Package.new
    package.workbook.add_worksheet { |s| s.add_row([ "Product name", "Qty", "Location" ]); s.add_row([ "Gloves", 12, "Store" ]) }
    file = Rack::Test::UploadedFile.new(StringIO.new(package.to_stream.read), "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", original_filename: "items.xlsx")
    post imports_path(org), params: { file: }
    import = @org.imports.last
    assert_equal({ "0" => "name", "1" => "quantity", "2" => "location" }, import.mapping)

    viewer = create_user
    add_member(@org, viewer, "viewer")
    sign_in viewer
    get new_import_path(org)
    assert_response :forbidden
  end

  test "a Trakr export: storage paths, count types as packs, several barcodes, MSL1 and Is Asset" do
    post imports_path(org), params: { file: fixture_file_upload("trakr_export.csv", "text/csv") }
    import = @org.imports.sole
    assert_equal "trakr", import.source
    mapping = import.mapping.transform_keys { |i| import.headers[i.to_i] }
    assert_equal({ "SKU" => "sku", "Name" => "name", "Count Type" => "pack_name", "Count Type Quantity" => "pack_quantity", "Barcodes" => "barcodes",
                   "UOM" => "unit", "Cost Price" => "cost", "Retail Price" => "price", "MSL1" => "min_quantity", "Storage Paths" => "location",
                   "Is Asset" => "is_asset" }, mapping.slice("SKU", "Name", "Count Type", "Count Type Quantity", "Barcodes", "UOM", "Cost Price", "Retail Price", "MSL1", "Storage Paths", "Is Asset"))
    assert_nil mapping["MSL2"]

    get import_path(import, **org)
    assert_match "looks like a Trakr export", response.body
    patch import_path(import, **org), params: { mapping: import.mapping }
    perform_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal "completed", import.reload.status

    gloves = @org.items.find_by!(sku: "GLV-100")
    assert_equal [ "0012345678905", "10012345678902" ], gloves.barcode_values.sort
    assert_equal [ [ "Case", 10 ] ], gloves.item_packs.map { |p| [ p.name, p.quantity ] }
    assert_equal [ 20, 4.25, "consumable" ], [ gloves.min_quantity, gloves.cost, gloves.item_type ]
    assert @org.locations.joins(:parent).exists?(name: "Shelf 1", parents_locations: { name: "Main Warehouse" }), "the first storage path"
    assert_not @org.locations.exists?(name: "Van 3"), "only the first storage path is used"

    drill = @org.items.find_by!(sku: "DRL-7")
    assert_equal "equipment", drill.item_type
    assert_empty drill.item_packs, "Each × 1 is the item itself"
    assert_equal [ "PPE", "Tools" ], [ gloves.category.name, drill.category.name ], "Trakr's Category column"
  end

  test "a Category column or a Folder one files items in categories, made inside each other as the path says" do
    tools = @org.categories.create!(name: "Tools")
    [ "Category", "Folder" ].each do |header|
      post imports_path(org), params: { file: Rack::Test::UploadedFile.new(StringIO.new("Name,#{header}\nDrill #{header},tools > Power tools\nRag #{header},Supplies\n"),
                                                                           "text/csv", original_filename: "items.csv") }
      import = @org.imports.last
      assert_equal({ "0" => "name", "1" => "category" }, import.mapping, header)
      patch import_path(import, **org), params: { mapping: import.mapping }
      perform_enqueued_jobs { post start_import_path(import, **org) }
      assert_equal "completed", import.reload.status
      assert_equal "Tools › Power tools", @org.items.find_by!(name: "Drill #{header}").category.path_name
      assert_equal "Supplies", @org.items.find_by!(name: "Rag #{header}").category.path_name
    end
    assert_equal [ tools ], @org.categories.roots.where(name: "Tools").to_a, "the category already there, found by name"
    assert_equal 3, @org.categories.count
  end

  test "managers reach Import from Settings, which opens on the first section they can use; viewers get no Settings" do
    manager = add_member(@org, nil, "manager").user
    sign_in manager
    get dashboard_path(org)
    settings = css_select("aside a").find { |a| a.text.squish == "Settings" }
    assert settings, "managers see Settings"
    assert_equal settings_vendors_path(org), settings["href"]
    get settings["href"]
    assert_select "nav[aria-label=Settings] a[href=?]", imports_path(org), text: "Import"
    assert_select "nav[aria-label=Settings] a", text: "General", count: 0
    get imports_path(org)
    assert_response :success

    sign_in add_member(@org, nil, "viewer").user
    get dashboard_path(org)
    assert_empty css_select("aside a").select { |a| a.text.squish == "Settings" }
  end
end
