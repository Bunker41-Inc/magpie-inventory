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

  # Upload as Sales or usage, keep the guessed columns, choose where it sold and check the file (ADR-068).
  def upload(csv, name: "items-sales.csv", location: @store)
    post imports_path(org), params: { kind: "sales", file: Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: name) }
    import = @org.imports.last
    assert_redirected_to import_path(import, **org)
    patch import_path(import, **org), params: { mapping: import.mapping, default_location_id: location&.id }
    import.reload
  end

  def take_off(import) = perform_enqueued_jobs { post start_import_path(import, **org) }

  def lines(import) = Imports::Sales::Lines.new(import.reload)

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
    assert import.sales?
    assert_equal({ "0" => "date", "1" => "name", "2" => "variation", "3" => "sku", "4" => "barcode", "5" => "quantity", "6" => "location" }, import.mapping, "columns guessed from the till's headings")
    assert_equal "validated", import.status
    assert_equal({ [ cap.id, @store.id ] => 3, [ tee.id, @store.id ] => 2, [ socks.id, @store.id ] => 1, [ cap.id, @king.id ] => 1 },
                 lines(import).to_h { |l| [ [ l.item_id, l.location_id ], l.quantity ] })
    assert_equal 10, level(cap, @store), "a preview changes nothing"

    get import_path(import, **org)
    assert_select "td", text: "Mystery hat · HAT-9"
    assert_select "td", text: "No item matches"
    assert_select "p", /dates run from November 25, 2026 to November 26, 2026/
    assert_select "form[action=?] button", start_import_path(import, **org), text: "Take off stock"
    take_off(import)
    follow_redirect!
    assert_match "Sales taken off stock, except 1 line", response.body, "King St has no caps"
    assert_select "button", text: "Try again"
    assert_equal [ 7, 8, 9 ], [ level(cap, @store), level(tee, @store), level(socks, @store) ]
    assert_equal "usage", StockMovement.where(item: cap).order(:id).last.reason
    assert_equal [ "Sales taken off stock, except 1 line", "/imports/#{import.id}" ], Notification.where(user: @user).order(:id).last.slice(:title, :url_path).values

    stock!(cap, @king, 5)
    take_off(import)
    assert_equal [ 4, 7 ], [ level(cap, @king), level(cap, @store) ], "trying again applies only the line that failed"
    get import_path(import, **org)
    assert_match "Sales taken off stock.", response.body

    get errors_import_path(import, **org)
    assert_match "Mystery hat", response.body
    assert_no_match "Wool cap", response.body, "rows that were taken off aren't problems"
  end

  test "a Shopify sales report with net quantities, and files the importer can't use" do
    cap = create_item(@org, name: "Wool cap", sku: "CAP-1")
    stock!(cap, @store, 5)
    import = upload("Product title,Product variant title,Product variant SKU,Net items sold\nWool cap,Default Title,CAP-1,2\n")
    take_off(import)
    assert_equal 3, level(cap, @store)

    import = upload("Item,Price\nWool cap,30\n")
    assert_redirected_to import_path(import, **org)
    assert_equal "Map a column to Quantity sold or used first", flash[:alert]
    import = upload("Item,Qty\nNothing we sell,3\n")
    get import_path(import, **org)
    assert_match "Nothing in this file matched an item", response.body
    assert_select "button", text: "Take off stock", count: 0
    post start_import_path(import, **org)
    assert_equal "Nothing in this file matched an item.", flash[:alert]
  end

  test "the same file uploaded again only takes off what the first upload didn't" do
    cap = create_item(@org, name: "Wool cap", sku: "CAP-1")
    stock!(cap, @store, 10)
    csv = "Item,SKU,Qty\nWool cap,CAP-1,2\nRain hat,HAT-9,3\n"
    first = upload(csv)
    take_off(first)
    assert_equal 8, level(cap, @store)

    hat = create_item(@org, name: "Rain hat", sku: "HAT-9") # the row that didn't match, fixed
    stock!(hat, @store, 5)
    again = upload(csv)
    get import_path(again, **org)
    assert_select "[role=note]", /You've uploaded this file before/
    assert_select "td", /Already taken off/
    assert_select "a[href=?]", import_path(first, **org)
    take_off(again)
    assert_equal 8, level(cap, @store), "not taken off twice"
    assert_equal 2, level(hat, @store)
    assert_equal "earlier", lines(again).find { |l| l.item_id == cap.id }.result
    get import_path(again, **org)
    assert_match "Sales taken off stock.", response.body

    third = upload(csv)
    get import_path(third, **org)
    assert_select "p", /Everything that matched in this file was already taken off stock/
    assert_select "form[action=?]", start_import_path(third, **org), count: 0

    other = upload("Item,SKU,Qty\nWool cap,CAP-1,1\n") # a different file is its own sale
    take_off(other)
    assert_equal 7, level(cap, @store)
  end

  test "sales imports need Import data and Change stock, and only places they can change stock at" do
    get new_import_path(**org, kind: "sales")
    assert_select "input[name=kind][value=sales][checked]"
    get imports_path(org)
    assert_select "a[href=?]", new_import_path(**org, kind: "sales")

    import = upload("Item,Qty\nWool cap,1\n")
    crew = create_user
    add_member(@org, crew, "crew")
    sign_in crew
    get new_import_path(**org, kind: "sales")
    assert_response :forbidden

    viewer = @org.roles.create!(name: "Importer", permissions: %w[data.import items.manage])
    clerk = create_user
    @org.memberships.create!(user: clerk, role: viewer)
    sign_in clerk
    get imports_path(org)
    assert_select "a[href=?]", import_path(import, **org), count: 0, message: "a sales import isn't listed without Change stock"
    get new_import_path(**org, kind: "sales")
    assert_select "input[name=kind]", count: 0
    assert_no_difference -> { @org.imports.count } do
      post imports_path(org), params: { kind: "sales", file: Rack::Test::UploadedFile.new(StringIO.new("Item,Qty\nWool cap,1\n"), "text/csv", original_filename: "s.csv") }
    end
    assert_equal "You don't have permission to do that", flash[:alert]
    get import_path(import, **org)
    assert_response :forbidden
    assert_no_enqueued_jobs { post start_import_path(import, **org) }
    assert_equal "You don't have permission to do that", flash[:alert]

    kept = add_member(@org, nil, "manager", locations: [ @king ])
    sign_in kept.user
    post imports_path(org), params: { kind: "sales", file: Rack::Test::UploadedFile.new(StringIO.new("Item,Qty\nWool cap,1\n"), "text/csv", original_filename: "s.csv") }
    mine = @org.imports.last
    assert_equal @king.id, mine.option(:default_location_id), "their main place"
    get import_path(mine, **org)
    assert_select "select#default_location_id option[value=?]", @store.id.to_s, count: 0
    patch import_path(mine, **org), params: { mapping: mine.mapping, default_location_id: @store.id }
    assert_nil mine.reload.option(:default_location_id), "not a place they can change stock at"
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
