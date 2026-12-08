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

  test "every report and every view renders and exports in all formats" do
    get reports_path(org)
    assert_response :success
    pages = Reports.registry.flat_map { |key, klass| [ [ key, {} ], *klass.views.keys.drop(1).map { |view| [ key, { view: } ] } ] }
    assert_equal Reports.registry.size + 6, pages.size, "six views besides each report's first"
    pages.each do |key, params|
      get report_path(key, **org, **params)
      assert_response :success, "#{key} #{params}"
      %i[csv xlsx pdf].each do |format|
        get report_path(key, **org, **params, format:)
        assert_response :success, "#{key} #{params}.#{format}"
        assert_match(/filename="#{[ key, params[:view] ].compact.join("-")}-/, response.headers["Content-Disposition"]) unless format == :pdf
      end
    end
    [ settings_audit_log_path(org), settings_user_activity_path(org) ].each do |path|
      get path
      assert_response :success, path
      %i[csv xlsx pdf].each do |format|
        get path.sub(/\z/, ".#{format}")
        assert_response :success, "#{path}.#{format}"
      end
    end
    get report_path("inventory_summary", **org, format: :csv)
    assert_match "Filters", response.body
    assert_match "8", response.body # value 4 × 2
  end

  test "Reports lists every report: the six, or one for a module" do
    assert_equal Reports.registry.keys.sort, (ReportsController::CORE + ReportsController::MODULES.keys).sort
  end

  test "a report about another area lights up only Reports in the sidebar" do
    { [ "inventory_summary", "locations" ] => "Locations", [ "purchase_orders" ] => "Purchase orders", [ "checkouts" ] => "Check-outs", [ "jobs" ] => "Jobs" }.each do |(key, view), area|
      get report_path(key, **org, view:)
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
    get settings_user_activity_path(org)
    assert_response :forbidden
    get settings_audit_log_path(org)
    assert_response :forbidden
  end

  test "the old addresses of folded reports are gone, and the audit log isn't a report any more" do
    %w[locations transfers waste count_variance accuracy_trend audit_log user_activity].each do |key|
      get report_path(key, **org)
      assert_response :not_found, key
    end
  end

  test "views are a switch above the filters, and keep the filters that mean the same there" do
    get report_path("movements", **org, view: "waste", date_from: "2026-11-01", kind: "expired")
    assert_select ".segmented[aria-label=Show] a", 3
    assert_select ".segmented a[aria-current=true]", "Waste and write-offs"
    assert_select ".segmented a[href=?]", report_path("movements", **org, date_from: "2026-11-01", view: "transfers"), text: "Transfers"
    assert_select ".segmented a[href=?]", report_path("movements", **org, date_from: "2026-11-01"), text: "All changes"
    assert_select "form[data-controller=autosubmit] input[type=hidden][name=view][value=waste]"
    assert_select "label[for=kind]", "Why"
    assert_select "form .badge-accent", "2", "the view isn't counted as a filter"
    assert_select "a[href=?]", report_path("movements", **org, view: "waste"), text: "Clear filters"
    assert_select "input[name='filters[view]'][value=waste][form=save-view]"
    get report_path("movements", **org, view: "bogus")
    assert_select ".segmented a[aria-current=true]", "All changes"
  end

  test "a saved view of a merged report opens in its view, and its downloads in the background keep it" do
    post saved_reports_path(org), params: { report_key: "movements", name: "Write-offs", filters: { view: "waste", kind: "" } }
    saved = @org.saved_reports.sole
    assert_redirected_to report_path("movements", **org, saved: saved.id)
    assert_equal({ "view" => "waste" }, saved.filters)
    get reports_path(org)
    assert_select "a[href=?]", report_path("movements", **org, saved: saved.id), text: /Stock movements: Waste and write-offs/
    get report_path("movements", **org, saved: saved.id)
    assert_select "h1", "Write-offs"
    assert_select ".segmented a[aria-current=true]", "Waste and write-offs"

    export = @org.exports.create!(user: @user, kind: "movements", format: "csv", filters: { "view" => "transfers" })
    perform_enqueued_jobs { ExportJob.perform_later(export) }
    assert export.reload.completed?, export.error
    assert_match(/\Amovements-transfers-/, export.file.filename.to_s)
    assert_equal "Stock movements: Transfers", export.title
  end

  test "the audit log lists edits with who, what changed and from where, by area, for people who may see it" do
    patch item_path(@item, **org), params: { item: { name: "Oil filters" } }, headers: { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) Chrome/130.0 Safari/537.36" }
    location = create_location(@org, name: "Van")
    AuditEvent.create!(organization: @org, user: @user, action: "location.created", auditable: location, data: { "support_session_id" => 1 })

    get settings_audit_log_path(org)
    assert_response :success
    assert_select "nav[aria-label=Settings] a[aria-current=page]", text: "Audit log"
    assert_select "td", text: "Item updated"
    assert_select "td a[href=?]", item_path(@item, **org), text: "Oil filters"
    assert_select "td", text: /Name: Filters → Oil filters/
    assert_select "td", text: /Chrome on macOS/
    assert_select "td", text: "#{@user.name} (support)"

    get settings_audit_log_path(**org, kind: "location")
    assert_select "td", text: "Location created"
    assert_select "td", text: "Item updated", count: 0
    assert_select "select[name=kind] option[value=item]", text: "Item"

    post saved_reports_path(org), params: { report_key: "audit_log", name: "Locations", filters: { kind: "location" } }
    assert_redirected_to settings_audit_log_path(**org, saved: @org.saved_reports.last.id)
    get settings_audit_log_path(**org, format: :csv)
    assert_equal "When,Person,What,Record,Details,From", response.body.lines.first.strip

    member = add_member(@org, nil, "member").user
    sign_in member
    get settings_audit_log_path(org)
    assert_response :forbidden
  end

  test "Security & audit in Settings is for people who could see the audit log as a report" do
    get settings_vendors_path(org)
    assert_select "nav[aria-label=Settings] p", text: "Security & audit"
    assert_select "nav[aria-label=Settings] a[href=?]", settings_user_activity_path(org), text: "User activity"
    manager = add_member(@org, nil, "manager").user
    sign_in manager
    get settings_user_activity_path(org)
    assert_response :success
    assert_select "th", "Stock changes"
    sign_in add_member(@org, nil, "member").user
    get settings_vendors_path(org)
    assert_select "nav[aria-label=Settings] p", text: "Security & audit", count: 0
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

  test "stock usage and inactive inventory: the Inactive view is stock that hasn't moved in 90 days, or that wasn't used, with its value" do
    loc = create_location(@org, name: "Back room")
    idle = create_item(@org, name: "Idle widget", cost: "3")
    stock!(idle, loc, 4, actor: @org.memberships.first)
    get report_path("usage", **org, view: "inactive")
    assert_select ".segmented a[aria-current=true]", "Inactive"
    assert_select "input[type=number][name=days][value='90']"
    assert_match "hasn&#39;t moved in the last 90 days", response.body
    assert_no_match "Idle widget", response.body, "it was stocked today"
    get report_path("usage", **org, view: "inactive", kind: "unused")
    assert_select "label[for=kind]", "Inactive means"
    assert_select "select[name=kind] option[selected][value=unused]", "Nothing used or sold (dead stock)"
    assert_select "select[name=kind] option[value='']", "Nothing moved"
    assert_match "Idle widget", response.body
    assert_match "Value of inactive stock", response.body
    get report_path("usage", **org, view: "inactive", kind: "unused", format: :csv)
    assert_equal "Item,SKU,Location,Last used,On hand,Value on hand", response.body.lines.first.strip
    assert_match "Idle widget,", response.body
  end
end
