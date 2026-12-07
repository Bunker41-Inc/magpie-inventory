require "test_helper"

class ReportsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[checkouts jobs purchasing])
    @loc = create_location(@org, name: "Main")
    @item = create_item(@org, name: "Filters", cost: "2.00", min_quantity: 10)
    stock!(@item, @loc, 4, actor: @owner)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "every report renders and exports in all formats" do
    get reports_path(org)
    assert_response :success
    Reports.keys.each do |key|
      get report_path(key, **org)
      assert_response :success, key
      %i[csv xlsx pdf].each do |format|
        get report_path(key, **org, format:)
        assert_response :success, "#{key}.#{format}"
      end
    end
    get report_path("inventory_summary", **org, format: :csv)
    assert_match "Filters", response.body
    assert_match "8", response.body # value 4 × 2
  end

  test "a report about another area lights up only Reports in the sidebar" do
    { "locations" => "Locations", "purchase_orders" => "Purchase orders", "checkouts" => "Check-outs", "jobs" => "Jobs" }.each do |key, area|
      get report_path(key, **org)
      assert_select "nav[aria-label=Primary] a[aria-current=page]", 1, key
      assert_select "nav[aria-label=Primary] a[aria-current=page]", text: "Reports"
      assert_select "nav[aria-label=Primary] a[aria-current=page]", text: area, count: 0
    end
    get locations_path(org)
    assert_select "nav[aria-label=Primary] a[aria-current=page]", text: "Locations"
  end

  test "movement report filters by date and reason" do
    get report_path("movements", **org, kind: "initial", date_from: Date.current.to_s)
    assert_match "Starting stock", response.body
    get report_path("movements", **org, kind: "loss")
    assert_match "No results", response.body
  end

  test "cost columns are hidden from people who can't see costs" do
    member = create_user
    add_member(@org, member, "member")
    sign_in member
    get report_path("inventory_summary", **org, format: :csv)
    assert_no_match(/Value/, response.body.lines.first)
  end

  test "exports need permission and user activity needs audit permission" do
    member = create_user
    add_member(@org, member, "member")
    sign_in member
    get report_path("inventory_summary", **org, format: :xlsx)
    assert_response :forbidden
    get report_path("user_activity", **org)
    assert_response :forbidden
  end

  test "the audit log lists edits with who, what changed and from where, by area, for people who may see it" do
    patch item_path(@item, **org), params: { item: { name: "Oil filters" } }, headers: { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) Chrome/130.0 Safari/537.36" }
    location = create_location(@org, name: "Van")
    AuditEvent.create!(organization: @org, user: @user, action: "location.created", auditable: location, data: { "support_session_id" => 1 })

    get report_path("audit_log", **org)
    assert_response :success
    assert_select "td", text: "Item updated"
    assert_select "td a[href=?]", item_path(@item, **org), text: "Oil filters"
    assert_select "td", text: /Name: Filters → Oil filters/
    assert_select "td", text: /Chrome on macOS/
    assert_select "td", text: "#{@user.name} (support)"

    get report_path("audit_log", **org, kind: "location")
    assert_select "td", text: "Location created"
    assert_select "td", text: "Item updated", count: 0
    assert_select "select[name=kind] option[value=item]", text: "Item"

    member = add_member(@org, nil, "member").user
    sign_in member
    get report_path("audit_log", **org)
    assert_response :forbidden
  end

  test "Save this view is its own form, not one inside the filters" do
    get report_path("movements", **org)
    # A form inside a form is dropped by the browser: the required name then
    # kept the filters from applying, and Save submitted the filters.
    assert_select "form[data-controller=autosubmit] form", count: 0
    assert_select "form#save-view[action=?][method=post]", saved_reports_path(org)
    assert_select "input[name=name][required][form=save-view]"
    assert_select "input[type=submit][value=Save][form=save-view]"
  end

  test "saved reports and background full export" do
    post saved_reports_path(org), params: { report_key: "low_stock", name: "My low stock", filters: { category_id: "" } }
    saved = @org.saved_reports.sole
    get report_path("low_stock", **org, saved: saved.id)
    assert_response :success

    perform_enqueued_jobs do
      post exports_path(org)
    end
    export = @org.exports.sole
    assert export.completed?, export.error
    assert_equal [ "full_archive", "zip", "application/zip" ], [ export.kind, export.format, export.file.content_type ]
    assert_match(/-everything-.*\.zip\z/, export.file.filename.to_s)
    get export_path(export, **org)
    assert_response :success

    other = create_user
    add_member(@org, other, "admin")
    sign_in other
    get export_path(export, **org)
    assert_response :not_found, "exports are private to the person who made them"
  end

  test "the Exports page offers everything to people who see the whole organization, and the workbook to others" do
    get exports_path(org)
    assert_select "form[action=?] input[name=kind][value=full_archive]", exports_path(org)
    assert_select "form input[name=kind][value=full_inventory]"
    assert_match "every photo and file uploaded", response.body

    kept = create_user
    add_member(@org, kept, "manager", locations: [ @loc ])
    sign_in kept
    get exports_path(org)
    assert_select "input[name=kind][value=full_archive]", count: 0
    perform_enqueued_jobs { post exports_path(org), params: { kind: "full_archive" } }
    export = @org.exports.where(user: kept).sole
    assert_equal [ "full_inventory", "xlsx" ], [ export.kind, export.format ], "asking for everything without seeing everything gets the workbook"
    assert export.completed?, export.error
  end

  test "CSV exports neutralize formula injection" do
    create_item(@org, name: "=HYPERLINK(\"http://evil\")")
    get report_path("inventory_summary", **org, format: :csv)
    assert_match "'=HYPERLINK", response.body
  end

  test "usage and dead stock: the Show filter switches to stock that wasn't used, with its value" do
    loc = create_location(@org, name: "Back room")
    idle = create_item(@org, name: "Idle widget", cost: "3")
    stock!(idle, loc, 4, actor: @org.memberships.first)
    get report_path("usage", **org, kind: "unused")
    assert_select "label[for=kind]", "Show"
    assert_select "select[name=kind] option[selected][value=unused]", "Not used in the period (dead stock)"
    assert_select "select[name=kind] option[value='']", "Used in the period"
    assert_match "Idle widget", response.body
    assert_match "Value of stock not used", response.body
    get report_path("usage", **org, kind: "unused", format: :csv)
    assert_match "Idle widget,", response.body
  end
end
