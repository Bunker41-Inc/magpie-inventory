require "test_helper"

# Smaller things the help guides had to work around (docs/DECISIONS.md
# ADR-041), one test per fix.
class GuideLooseEndsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org(features: %w[lots serials purchasing])
    @shop = create_location(@org, name: "Shop")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  # ---- time zone --------------------------------------------------------------------

  test "times on screen follow your own time zone, or the organization's when you haven't picked one" do
    @org.update!(time_zone: "UTC")
    item = create_item(@org, name: "Gloves")
    stock!(item, @shop, 3, actor: @owner)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    count.update_columns(status: "voided", voided_at: Time.utc(2026, 1, 15, 23, 30), void_reason: "Wrong shelf")

    get review_stock_count_path(count, **org)
    assert_match "Cancelled January 15, 2026 23:30", response.body

    @user.update!(time_zone: "Auckland") # UTC+13 in January
    get review_stock_count_path(count, **org)
    assert_match "Cancelled January 16, 2026 12:30", response.body

    get account_path
    assert_select "#time-zone-hint", text: /Leave it on Use organization time zone to see the same times as your team/
    get settings_organization_path(org)
    assert_select "#org-time-zone-hint", text: /picks their own time zone in Your account/
  end

  # ---- Scan shortcut ----------------------------------------------------------------

  test "the home-screen Scan shortcut opens Scan in your organization, its camera opening, after signing in if need be" do
    get "/manifest.json"
    shortcut = JSON.parse(response.body)["shortcuts"].find { |s| s["name"] == "Scan" }
    assert_equal "/go/scan?open=1", shortcut["url"]

    get shortcut["url"]
    assert_redirected_to "/o/#{@org.slug}/scan?open=1"

    sign_out @user
    get shortcut["url"]
    assert_redirected_to new_user_session_path
    post user_session_path, params: { user: { email: @user.email, password: "correct horse battery" } }
    assert_redirected_to "/go/scan?open=1"
  end

  # ---- hand scanners ----------------------------------------------------------------

  test "screens that ask for an item take a hand scanner's code the way their own scanner head does" do
    get waste_path(org)
    assert_select "[data-scan-mode=waste] [data-controller=scan-head][data-scan-head-mode-value=waste]"
    get usage_path(org)
    assert_select "[data-scan-mode=use] [data-controller=scan-head][data-scan-head-mode-value=use]"
    get new_adjustment_path(org)
    assert_select "[data-scan-mode=adjust] [data-controller=scan-head][data-scan-head-mode-value=adjust]"
    get new_transfer_path(org)
    assert_select "[data-scan-mode=move] [data-controller=scan-head][data-scan-head-mode-value=move]"

    drill = create_item(@org, name: "Drill", serialized: true)
    vendor = @org.vendors.create!(name: "Acme Supply")
    po = @org.purchase_orders.create!(vendor:, ship_to_location: @shop, status: "ordered")
    line = po.lines.create!(item: drill, quantity_ordered: 2, unit_cost: 50, units_per_package: 1)
    get new_purchase_order_receipt_path(po, **org)
    assert_select "form[data-scan-mode=receive][data-controller~=receive]" do
      assert_select "[data-receive-target=message][hidden]"
      assert_select "button[data-action~='receive#scanHere'][data-receive-line-param=?]", line.id.to_s
      assert_select "#receive-scanner[data-controller=scan-head][data-scan-head-mode-value=receive]"
      assert_select "textarea[data-action~='focus->receive#choose']"
    end
  end

  # ---- lots during a count ------------------------------------------------------------

  test "a lot that turns up during a count is added with its number and expiry, and its stock arrives at the end" do
    oil = create_item(@org, name: "Gear oil", track_lots: true)
    oil.item_barcodes.create!(organization: @org, value: "OIL-100")
    a1 = oil.lots.create!(organization: @org, number: "A1", expires_on: Date.new(2027, 1, 31))
    post_stock(@org, @owner, ledger_line(oil, @shop, 5, "receipt", lot: a1))
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    entries = stock_count_entries_path(count, **org)

    # One lot here: a scan counts it, as before.
    post entries, params: { client_uuid: "e1", code: "OIL-100", location_id: @shop.id }, as: :json
    assert_equal "ok", response.parsed_body["status"]

    # "Another lot here": a new lot number, with its expiry.
    assert_difference -> { oil.lots.count }, 1 do
      post entries, params: { client_uuid: "e2", item_id: oil.id, location_id: @shop.id, lot_number: " B2 ", lot_expires_on: "2027-03-01", quantity: "4", mode: "add" }, as: :json
    end
    assert_response :success
    b2 = oil.lots.find_by!(number: "B2")
    assert_equal Date.new(2027, 3, 1), b2.expires_on
    new_line = count.lines.find_by!(lot: b2)
    assert new_line.added_during_count?
    assert_equal 0, new_line.expected_quantity, "a new lot had nothing here when counting began"
    assert_equal 4, new_line.counted_quantity
    assert_equal 5, level(oil, @shop, lot: a1), "stock doesn't change while counting"

    # Two lots here now: a scan asks which, listing the item's lots.
    assert_no_difference -> { StockCountEntry.count } do
      post entries, params: { client_uuid: "e3", code: "OIL-100", location_id: @shop.id }, as: :json
    end
    assert_response :unprocessable_content
    body = response.parsed_body
    assert_equal "lot_needed", body["status"]
    assert_equal "Gear oil has several lots at Shop. Which lot is this?", body["message"]
    assert_equal({ "id" => oil.id, "name" => "Gear oil" }, body["item"])
    assert_equal @shop.id, body.dig("location", "id")
    assert_equal [ "A1", "B2" ], body["lots"].pluck("number")

    # Answering with a known lot, in any case, counts it there and makes no new lot.
    assert_no_difference -> { oil.lots.count } do
      post entries, params: { client_uuid: "e4", code: "OIL-100", item_id: oil.id, location_id: @shop.id, lot_number: "a1", quantity: "2" }, as: :json
    end
    assert_equal 3, count.lines.find_by!(lot: a1).counted_quantity

    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Analysis.for(count.reload).unresolved.each { |row| Counts::Workflow.resolve!(count:, actor: @owner, line: row.line, resolution: "adjust", note: "Counted") }
    Counts::Complete.call(count: count.reload, actor: @owner)
    assert_equal 3, level(oil, @shop, lot: a1)
    assert_equal 4, level(oil, @shop, lot: b2)
  end

  test "a lot-tracked item with no line at a place asks which lot, over the API too, and only of someone who can count there" do
    oil = create_item(@org, name: "Gear oil", track_lots: true)
    oil.item_barcodes.create!(organization: @org, value: "OIL-100")
    oil.lots.create!(organization: @org, number: "A1")
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    token = ApiToken.issue!(organization: @org, user: @user, name: "Phone", scopes: %w[counts read])
    headers = { "Authorization" => "Bearer #{token.token}", "Accept" => "application/json" }

    post "/api/v1/stock_counts/#{count.id}/entries", params: { client_uuid: "a1", code: "OIL-100", location_id: @shop.id }, headers: headers
    assert_response :unprocessable_content
    error = response.parsed_body["error"]
    assert_equal "lot_needed", error["code"]
    assert_equal "Which lot of Gear oil is this?", error["message"]
    assert_equal [ "A1" ], error.dig("details", "lots")

    post "/api/v1/stock_counts/#{count.id}/entries", params: { client_uuid: "a2", code: "OIL-100", location_id: @shop.id, lot_number: "C3", lot_expires_on: "not a date" }, headers: headers
    assert_response :unprocessable_content
    assert_equal "Enter the expiry date as a date", response.parsed_body.dig("error", "message")

    post "/api/v1/stock_counts/#{count.id}/entries", params: { client_uuid: "a3", code: "OIL-100", location_id: @shop.id, lot_number: "C3" }, headers: headers
    assert_response :success
    assert_equal "C3", count.lines.find_by!(item: oil).lot.number

    elsewhere = create_location(@org, name: "Van")
    counter_user = create_user(name: "Kit")
    counter = add_member(@org, counter_user, "member", locations: [ @shop ])
    assert_raises(Authorization::NotAuthorized) do
      Counts::RecordEntry.call(count:, actor: counter, client_uuid: "m1", item: oil, location: elsewhere)
    end
  end

  test "the count screen offers Another lot here on lot-tracked lines and has the lot sheet" do
    oil = create_item(@org, name: "Gear oil", track_lots: true)
    a1 = oil.lots.create!(organization: @org, number: "A1")
    post_stock(@org, @owner, ledger_line(oil, @shop, 5, "receipt", lot: a1))
    gloves = create_item(@org, name: "Gloves")
    stock!(gloves, @shop, 2, actor: @owner)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count

    get stock_count_path(count, **org)
    assert_select "button[data-action='count-session#anotherLot']", count: 1
    assert_select "button[data-action='count-session#anotherLot'][data-item-id=?][data-location-id=?]", oil.id.to_s, @shop.id.to_s, text: "Another lot here"
    assert_select "dialog[data-count-session-target=lotDialog] form[data-action='submit->count-session#countLot']" do
      assert_select "input[name=lot_number][maxlength='60']"
      assert_select "input[name=quantity]"
      assert_select "input[name=lot_expires_on][type=date]"
    end
  end

  # ---- archived places ----------------------------------------------------------------

  test "archived places are listed on Locations and can be restored by people who manage locations" do
    old = create_location(@org, name: "Old van")
    patch archive_location_path(old, **org)
    follow_redirect!
    assert_match "Old van archived. You can bring it back from Archived places below.", response.body
    assert_select "details summary", text: /Archived places \(1\)/
    assert_select "form[action=?] button", restore_location_path(old, **org), text: "Restore"

    viewer_user = create_user(name: "Vic")
    add_member(@org, viewer_user, "viewer")
    sign_in viewer_user
    get locations_path(org)
    assert_select "details summary", text: /Archived places \(1\)/
    assert_select "form[action=?]", restore_location_path(old, **org), count: 0

    sign_in @user
    assert_difference -> { AuditEvent.where(action: "location.restored").count }, 1 do
      patch restore_location_path(old, **org)
    end
    assert_nil old.reload.archived_at
    follow_redirect!
    assert_match "Old van is back in your locations.", response.body
    get locations_path(org)
    assert_select "details summary", text: /Archived places/, count: 0
  end

  # ---- custom fields ------------------------------------------------------------------

  test "a checkbox field can't be made required, since unticked is an answer" do
    post settings_custom_fields_path(org), params: { custom_field_definition: { name: "Hazardous", field_type: "checkbox", required: "1" } }
    field = @org.custom_field_definitions.find_by!(name: "Hazardous")
    assert_not field.required?

    get edit_settings_custom_field_path(field, **org)
    assert_select "[data-custom-field-form-target=required][hidden]"
    assert_select "[data-custom-field-form-target=choices][hidden]"

    get new_settings_custom_field_path(org)
    assert_select "form[data-controller=custom-field-form]"
    assert_select "[data-custom-field-form-target=required]:not([hidden])"
  end

  # ---- serial numbers -----------------------------------------------------------------

  test "a serial number registered before it arrives says Not in stock" do
    drill = create_item(@org, name: "Drill", serialized: true)
    post item_serials_path(drill, **org), params: { item_unit: { serial_number: "D-1" } }
    get item_serials_path(drill, **org)
    assert_select "td span", text: "Not in stock"
    assert_no_match ">Retired<", response.body
  end

  # ---- item type ------------------------------------------------------------------------

  test "the Type hint says what Type does, not that only tools can be checked out" do
    get new_item_path(org)
    assert_select "p.hint", text: "Sets the icon shown without a photo, and the item list can filter by it. Any item can be checked out."
  end
end
