require "test_helper"

# Forecasting from usage (ADR-078) through the screens: days left on the item page and in the items list, the
# suggested minimum and Set suggested minimums (with putting them back), Home's Needs you row, What to reorder, the
# vendor's learned lead time and the API.
class ForecastingTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | [ "purchasing" ])
    @now = Time.current
    @shop = create_location(@org, name: "Shop").tap { |l| l.update_columns(created_at: @now - 120.days) }
    @vendor = @org.vendors.create!(name: "Northern Filtration", lead_time_days: 5)
    @filters = @org.categories.create!(name: "Filters")
    @filter = item("Air filter", vendor: @vendor, category: @filters)
    stock!(@filter, @shop, 130, actor: @owner)
    (1..30).each { |n| use(@filter, 3, days_ago: (n * 3) - 1) } # about 1 a day; 40 left
    @rare = item("Rare part")
    stock!(@rare, @shop, 10, actor: @owner)
    [ 10, 20 ].each { |d| use(@rare, 1, days_ago: d) }
    Inventory::Forecast.refresh!(@org, now: @now)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }
  def item(name, **attrs) = create_item(@org, name:, **attrs).tap { |i| i.update_columns(created_at: @now - 120.days) }
  def use(item, quantity, days_ago:) = at_clock(@now - days_ago.days) { post_stock(@org, @owner, ledger_line(item, @shop, -quantity, "usage")) }
  def rate(item) = UsageRate.find_by!(organization: @org, item:, location: nil)
  def today = @org.zone.today

  test "the item page says how fast it's used, how long it lasts and what it's based on" do
    days = (40 / rate(@filter).daily_rate).floor
    get item_path(@filter, **org)
    assert_select "#usage h2", "How fast it's used"
    assert_select "#usage", text: /You use about 1 a day\./
    assert_select "#usage", text: /90 ea used, 30 times, in the last 90 days; recent weeks count more\./
    assert_select "a[href='#usage']", text: /About #{days} days left at this rate · runs out around #{(today + days).strftime('%b %-d')}/

    get item_path(@rare, **org)
    assert_select "#usage", text: /Not enough history yet: used twice in the last 90 days\. Magpie needs at least 3 uses over 2 weeks/
    assert_select "a[href='#usage']", count: 0
    assert_select "#suggested-minimum", count: 0
  end

  test "one tap sets the suggested minimum, recorded with what it was, and it can be put back" do
    minimum = Inventory::Forecast.minimum_for(@filter, rate(@filter).daily_rate, 5).to_i
    get item_path(@filter, **org)
    assert_select "#suggested-minimum", text: /Suggested minimum #{minimum} ea: you use about 1 a day and Northern Filtration takes 5 days, plus 7 days to spare\./
    assert_select "#suggested-minimum button", text: "Set minimum to #{minimum} ea"

    key = "#{@filter.id}-"
    post minimum_suggestions_path(**org), params: { return_to: "item", rows: { key => { apply: "1", min_quantity: minimum.to_s, reorder_quantity: "28" } } }
    event = @org.audit_events.where(action: "item.updated").last
    assert_redirected_to item_path(@filter, done: event.data["batch"], **org)
    assert_equal [ minimum, 28 ], [ @filter.reload.min_quantity, @filter.reorder_quantity ]
    assert_equal({ "min_quantity" => [ nil, minimum ], "reorder_quantity" => [ nil, 28 ] }, event.data["changes"].transform_values { |f, t| [ f, t&.to_d ] })
    assert_equal "suggested_minimums", event.data["from"]
    follow_redirect!
    assert_select "#suggested-minimum", count: 0, text: nil
    assert_select "form[action='#{put_back_minimum_suggestions_path(**org)}'] button", text: "Put it back"

    post put_back_minimum_suggestions_path(**org), params: { batch: event.data["batch"], return_to: "item", item_id: @filter.id }
    assert_nil @filter.reload.min_quantity
    assert_nil @filter.reorder_quantity
    assert_match "1 minimum put back", flash[:notice]
  end

  test "putting back leaves a minimum someone changed since" do
    post minimum_suggestions_path(**org), params: { rows: { "#{@filter.id}-" => { apply: "1", min_quantity: "15", reorder_quantity: "" } } }
    batch = @org.audit_events.where(action: "item.updated").last.data["batch"]
    @filter.update!(min_quantity: 20)
    post put_back_minimum_suggestions_path(**org), params: { batch: }
    assert_equal 20, @filter.reload.min_quantity
    assert_match "1 minimum changed again since, so it was left", flash[:notice]
  end

  test "Set suggested minimums: a preview to check, change and narrow down; nothing saved until it's confirmed" do
    tape = item("Tape")
    stock!(tape, @shop, 500, actor: @owner)
    tape.update!(min_quantity: 400) # far more than 1 a day needs
    (1..30).each { |n| use(tape, 3, days_ago: (n * 3) - 1) }
    Inventory::Forecast.refresh!(@org, now: @now)

    get minimum_suggestions_path(**org)
    assert_response :success
    assert_select "tbody tr", 2
    assert_select "tbody tr", text: /Air filter.*No minimum/m
    assert_select "tbody tr", text: /Tape.*Higher than needed/m
    assert_select "input[type=checkbox][name='rows[#{@filter.id}-][apply]'][checked]"
    assert_select "input[type=checkbox][name='rows[#{tape.id}-][apply]']:not([checked])", 1, "lowering a minimum starts unticked"
    assert_nil @filter.reload.min_quantity, "looking changes nothing"

    get minimum_suggestions_path(vendor: @vendor.id, **org)
    assert_select "tbody tr", 1
    get minimum_suggestions_path(category: @filters.id, kind: "high", **org)
    assert_select "tbody tr", 0

    post minimum_suggestions_path(**org), params: { rows: {
      "#{@filter.id}-" => { apply: "1", min_quantity: "14", reorder_quantity: "30" },
      "#{tape.id}-" => { apply: "0", min_quantity: "12", reorder_quantity: "" }
    } }
    assert_equal [ 14, 30 ], [ @filter.reload.min_quantity, @filter.reorder_quantity ], "as edited"
    assert_equal 400, tape.reload.min_quantity, "unticked"
    assert_match "1 minimum set", flash[:notice]
  end

  test "a bad number sets nothing at all" do
    tape = item("Tape")
    post minimum_suggestions_path(**org), params: { rows: {
      "#{@filter.id}-" => { apply: "1", min_quantity: "14", reorder_quantity: "" },
      "#{tape.id}-" => { apply: "1", min_quantity: "lots", reorder_quantity: "" }
    } }
    assert_nil @filter.reload.min_quantity
    assert_match "Nothing was set. Tape: type a number", flash[:alert]
  end

  test "a place's own minimum is suggested per place, from use there" do
    truck = create_location(@org, name: "Truck").tap { |l| l.update_columns(created_at: @now - 120.days) }
    stock!(@filter, truck, 60, actor: @owner)
    level = @org.reorder_levels.create!(item: @filter, location: truck, min_quantity: 200)
    (1..10).each { |n| at_clock(@now - (n * 3).days) { post_stock(@org, @owner, ledger_line(@filter, truck, -2, "usage")) } }
    Inventory::Forecast.refresh!(@org, now: @now)
    get item_path(@filter, **org)
    assert_select "#minimums", text: /Used about .* here/
    assert_select "#minimums button", text: /Set Truck's minimum to/
    get minimum_suggestions_path(location: truck.id, **org)
    assert_select "tbody tr", text: /Air filter.*Truck/m
    post minimum_suggestions_path(**org), params: { rows: { "#{@filter.id}-#{truck.id}" => { apply: "1", min_quantity: "12", reorder_quantity: "" } } }
    assert_equal 12, level.reload.min_quantity
    assert_equal "item.minimum_set", @org.audit_events.last.action
  end

  test "only people who manage items see or set suggested minimums" do
    viewer = create_user
    add_member(@org, viewer, "viewer")
    sign_in viewer
    get minimum_suggestions_path(**org)
    assert_response :forbidden
    post minimum_suggestions_path(**org), params: { rows: { "#{@filter.id}-" => { apply: "1", min_quantity: "9" } } }
    assert_nil @filter.reload.min_quantity
    get item_path(@filter, **org)
    assert_select "#suggested-minimum form", count: 0
  end

  test "items list: a Runs out column, soonest first, and only what runs out within 14 days" do
    get items_path(sort: "runs_out", **org)
    assert_select "th", "Runs out"
    names = css_select("tbody tr td a").map(&:text).map(&:strip).reject(&:blank?)
    assert_operator names.index("Air filter"), :<, names.index("Rare part")
    days = (40 / rate(@filter).daily_rate).floor
    assert_select "tbody tr", text: /Air filter.*#{(today + days).strftime('%b %-d')}.*#{days} days/m

    get items_path(runs_out: "14", **org)
    assert_select "tbody tr", 0
    use(@filter, 30, days_ago: 0.5)
    Inventory::Forecast.refresh!(@org, now: @now)
    get items_path(runs_out: "14", **org)
    assert_select "tbody tr", 1
    assert_select "tbody tr", text: /Air filter/
  end

  test "Home's Needs you: items that will run out before more can arrive" do
    get dashboard_path(**org)
    assert_no_match "will run out before more can arrive", response.body
    use(@filter, 37, days_ago: 0.5) # 3 left: gone in about 3 days, Northern Filtration takes 5
    Inventory::Forecast.refresh!(@org, now: @now)
    get dashboard_path(**org)
    assert_match "1 item will run out before more can arrive", response.body
    assert_match(/Air filter runs out around .*; ordered today, more would arrive around #{(today + 5).strftime('%b %-d')}/, response.body)
    get items_path(runs_out: "delivery", sort: "runs_out", **org)
    assert_select "tbody tr", 1
  end

  test "What to reorder: without a usual amount, about four weeks' use rather than just enough to reach the minimum" do
    use(@filter, 36, days_ago: 0.5)
    Inventory::Forecast.refresh!(@org, now: @now)
    @filter.update!(min_quantity: 10) # 4 on hand
    get reorder_suggestions_path(**org)
    weeks = Inventory::Forecast.reorder_for(@filter, rate(@filter).daily_rate)
    assert_operator weeks, :>, 6
    assert_select "tbody tr td.num.font-semibold", text: "#{weeks.to_i} ea"
    assert_match(/4 weeks&#39; use at about \d+ a day/, response.body)
    @filter.update!(reorder_quantity: 8)
    get reorder_suggestions_path(**org)
    assert_select "tbody tr td.num.font-semibold", text: "8 ea"
    assert_no_match "weeks&#39; use at", response.body
  end

  test "the vendor page says how long orders usually take, and one tap uses it" do
    [ 6, 7, 6 ].each_with_index do |days, n|
      po = @org.purchase_orders.create!(vendor: @vendor, ship_to_location: @shop)
      po.update_columns(status: "received", ordered_at: @now - (40 + n).days)
      po.receipts.create!(organization: @org, location: @shop, idempotency_key: SecureRandom.uuid, received_at: @now - (40 + n - days).days)
    end
    get settings_vendor_path(@vendor, **org)
    assert_select "#learned-lead-time", text: /Usually arrives in 6 days \(last 3 orders\) · you set 5 days\./
    assert_select "#learned-lead-time button", "Use 6 days"

    patch lead_time_settings_vendor_path(@vendor, **org)
    assert_equal 6, @vendor.reload.lead_time_days
    event = @org.audit_events.where(action: "vendor.updated").last
    assert_equal [ 5, 6 ], event.data["changes"]["lead_time_days"]
    follow_redirect!
    assert_select "#learned-lead-time button", count: 0

    member = create_user
    add_member(@org, member, "member")
    sign_in member
    @vendor.update!(lead_time_days: nil)
    patch lead_time_settings_vendor_path(@vendor, **org)
    assert_nil @vendor.reload.lead_time_days, "ordering is a purchasing job"
  end

  test "the API gives each item's forecast" do
    token = ApiToken.issue!(organization: @org, user: @user, name: "Test", scopes: %w[read])
    headers = { "Authorization" => "Bearer #{token.token}", "Accept" => "application/json" }
    get "/api/v1/items/#{@filter.id}", headers:, as: :json
    forecast = response.parsed_body.dig("data", "forecast")
    assert forecast["enough_history"]
    assert_equal (40 / rate(@filter).daily_rate).floor, forecast["days_left"]
    assert_equal [ "90", 30, 5, "typed", "new" ], forecast.values_at("used", "uses", "lead_time_days", "lead_time_source", "minimum_suggestion")
    assert_equal Quantity.to_api(Inventory::Forecast.minimum_for(@filter, rate(@filter).daily_rate, 5)), forecast["suggested_minimum"]

    get "/api/v1/items", headers:, as: :json
    rare = response.parsed_body["data"].find { |i| i["id"] == @rare.id }["forecast"]
    assert_equal [ false, nil, nil, nil, 2 ], rare.values_at("enough_history", "daily_usage", "days_left", "suggested_minimum", "uses")
  end
end
