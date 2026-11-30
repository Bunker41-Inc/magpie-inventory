require "test_helper"

# Sales from a till system's export, and auto repair's vehicles and part
# numbers (ADR-034).
class SalesAndPartsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org(use_case: "apparel")
    @store = create_location(@org, name: "Queen St", kind: "store")
    @king = create_location(@org, name: "King St", kind: "store")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def upload(csv, name: "items-sales.csv", location: @store)
    post sales_imports_path(org), params: { file: Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: name), location_id: location&.id }
    @org.sales_imports.last
  end

  # ---- sales ------------------------------------------------------------------------

  test "a Square-style export: matched by SKU, then barcode, then name and variation; rows added up; returns go back" do
    group = Items::Variants.new(organization: @org, actor: @org.memberships.first, name: "Classic tee", options: [ { "name" => "Size", "values" => "M" }, { "name" => "Colour", "values" => "Black" } ], shared: {})
    assert group.save
    tee = group.created.first
    cap = create_item(@org, name: "Wool cap", sku: "CAP-1")
    socks = create_item(@org, name: "Socks")
    socks.item_barcodes.create!(organization: @org, value: "0123456789012")
    [ tee, cap, socks ].each { |i| stock!(i, @store, 10) }

    import = upload(<<~CSV)
      Date,Item,Variation,SKU,Barcode,Items Sold,Location
      2026-11-25,Wool cap,Regular,CAP-1,,2,
      2026-11-25,Classic tee,"M, Black",,,3,
      2026-11-26,Socks,,,0123456789012,1,
      2026-11-26,Wool cap,Regular,CAP-1,,1,
      2026-11-26,Wool cap,Regular,CAP-1,,1,King St
      2026-11-26,Mystery hat,,HAT-9,,4,
      2026-11-26,Classic tee,"M, Black",,,(1),
    CSV
    assert_redirected_to sales_import_path(import, **org)
    lines = import.lines.to_h { |l| [ [ l["item_id"], l["location_id"] ], l["quantity"].to_d ] }
    assert_equal({ [ cap.id, @store.id ] => 3, [ tee.id, @store.id ] => 2, [ socks.id, @store.id ] => 1, [ cap.id, @king.id ] => 1 }, lines)
    assert_equal [ "Mystery hat · HAT-9" ], import.unmatched.map { |u| u["what"] }
    assert_equal 10, level(cap, @store), "a preview changes nothing"

    follow_redirect!
    assert_select "td", text: "Mystery hat · HAT-9"
    post apply_sales_import_path(import, **org)
    follow_redirect!
    assert_match "Sales taken off stock, except 1 line", response.body, "King St has no caps"
    assert_equal [ 7, 8, 9 ], [ level(cap, @store), level(tee, @store), level(socks, @store) ]
    assert_equal "usage", StockMovement.where(item: cap).order(:id).last.reason

    stock!(cap, @king, 5)
    post apply_sales_import_path(import, **org)
    assert_equal [ 4, 7 ], [ level(cap, @king), level(cap, @store) ], "trying again applies only the line that failed"
  end

  test "a Shopify sales report with net quantities, and files the importer can't use" do
    cap = create_item(@org, name: "Wool cap", sku: "CAP-1")
    stock!(cap, @store, 5)
    import = upload("Product title,Product variant title,Product variant SKU,Net items sold\nWool cap,Default Title,CAP-1,2\n")
    post apply_sales_import_path(import, **org)
    assert_equal 3, level(cap, @store)

    upload("Item,Price\nWool cap,30\n")
    assert_response :unprocessable_content
    assert_match "No quantity column found", response.body
    upload("Item,Qty\nNothing we sell,3\n")
    assert_match "Nothing in this file matched an item", response.body
  end

  test "the same file uploaded again only takes off what the first upload didn't" do
    cap = create_item(@org, name: "Wool cap", sku: "CAP-1")
    stock!(cap, @store, 10)
    csv = "Item,SKU,Qty\nWool cap,CAP-1,2\nRain hat,HAT-9,3\n"
    first = upload(csv)
    post apply_sales_import_path(first, **org)
    assert_equal 8, level(cap, @store)

    hat = create_item(@org, name: "Rain hat", sku: "HAT-9") # the row that didn't match, fixed
    stock!(hat, @store, 5)
    again = upload(csv)
    get sales_import_path(again, **org)
    assert_select "[role=note]", /You've uploaded this file before/
    assert_select "td", /Already taken off/
    assert_select "a[href=?]", sales_import_path(first, **org)
    post apply_sales_import_path(again, **org)
    assert_equal 8, level(cap, @store), "not taken off twice"
    assert_equal 2, level(hat, @store)
    assert_equal "earlier", again.reload.result_for(again.lines.find { |l| l["item_id"] == cap.id })
    assert_equal "Sales taken off stock.", flash[:notice]

    third = upload(csv)
    get sales_import_path(third, **org)
    assert_select "p", /Everything that matched in this file was already taken off stock/
    assert_select "form[action=?]", apply_sales_import_path(third, **org), count: 0

    other = upload("Item,SKU,Qty\nWool cap,CAP-1,1\n") # a different file is its own sale
    post apply_sales_import_path(other, **org)
    assert_equal 7, level(cap, @store)
  end

  test "sales imports need Import data and Change stock" do
    crew = create_user
    add_member(@org, crew, "crew")
    sign_in crew
    get new_sales_import_path(org)
    assert_response :forbidden
  end

  # ---- auto repair --------------------------------------------------------------------

  test "auto repair jobs have a vehicle and VIN, shown on the job and when using parts" do
    shop, owner = setup_org(use_case: "auto_repair", features: %w[jobs])
    sign_in owner
    path = { script_name: "/o/#{shop.slug}" }
    get new_job_path(path)
    assert_select "input[name='job[vin]']"
    post jobs_path(path), params: { job: { name: "Brake job", client_name: "Patel", vehicle: "2019 Honda Civic", vin: "2hgfc2f5 9kh123456", status: "active" } }
    job = shop.jobs.last
    assert_equal "2HGFC2F59KH123456", job.vin
    get job_path(job, **path)
    assert_match "2019 Honda Civic", response.body
    assert_match "VIN 2HGFC2F59KH123456", response.body
    get usage_path(path)
    assert_select "select#job_id option", text: /Brake job · Patel · 2019 Honda Civic/

    post jobs_path(path), params: { job: { name: "Bad VIN", vin: "OIQ12", status: "active" } }
    assert_response :unprocessable_content
    get new_job_path(script_name: "/o/#{@org.slug}")
    assert_select "input[name='job[vin]']", count: 0, message: "only businesses that work on vehicles see it"
  end

  test "a part is found by any of its other part numbers or the vendor's" do
    pads = create_item(@org, name: "Brake pads (front)", vendor_sku: "BP-5521")
    patch item_path(pads, **org), params: { item: { name: pads.name, part_numbers_text: "45022-TBA-A01, D1578; 45022-TBA-A01" } }
    assert_equal %w[45022-TBA-A01 D1578], pads.reload.part_numbers
    assert_equal [ pads ], @org.items.search("d1578").to_a
    assert_equal [ pads ], @org.items.search("45022-TBA").to_a
    assert_equal [ pads ], @org.items.search("BP-5521").to_a
    get item_path(pads, **org)
    assert_select "dd", text: "45022-TBA-A01, D1578"
  end

  test "other part numbers come in with an import" do
    csv = "Part #,Description,OEM Number,Qty\nBP-1,Brake pads,\"45022-TBA-A01, D1578\",4\n"
    post imports_path(org), params: { file: Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: "parts.csv") }
    import = @org.imports.last
    assert_equal "part_numbers", import.mapping["2"]
    patch import_path(import, **org), params: { mapping: import.mapping, match_by: "sku", default_location_id: @store.id }
    perform_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal %w[45022-TBA-A01 D1578], @org.items.find_by!(sku: "BP-1").part_numbers
  end
end
