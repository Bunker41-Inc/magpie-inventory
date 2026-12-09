require "test_helper"

# Needs attention, grouped, with what can be done to a whole group (ADR-079).
class NeedsAttentionTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.parse("2026-12-08 17:00 UTC")
    @org, @user, @owner = setup_org(time_zone: "Eastern Time (US & Canada)")
    @org.update!(features: %w[purchasing])
    @shop = create_location(@org, name: "Shop")
    @northern = @org.vendors.create!(name: "Northern Filtration")
    @filters = 2.times.map { |i| low("Filter #{i}", vendor: @northern, reorder_quantity: 10) }
    @loose = low("Loose")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def low(name, **attrs)
    create_item(@org, name:, min_quantity: 5, **attrs).tap do |item|
      stock!(item, @shop, 3, actor: @owner)
      Alerts::Evaluator.check_stock(@org, [ item.id ])
    end
  end

  test "alerts are grouped by vendor with counts and actions, and a group opens to its alerts" do
    get notifications_path(tab: "attention", **org)
    assert_match "Needs attention (3)", response.body
    assert_select "#alert-groups > li", 2
    assert_select "#alert-group-stock-#{@northern.id}" do
      assert_select "a", text: /Northern Filtration: 2 low or out/
      assert_select "form[action=?] button", order_alerts_path(**org), text: /Order these/
      assert_select "form[action=?][data-turbo-confirm*='Dismiss all 2?']", dismiss_all_alerts_path(**org)
    end
    assert_select "#alert-group-stock-none" do
      assert_select "a", text: /No vendor: 1 low or out/
      assert_select "button", text: /Order these/, count: 0
      assert_match "need a vendor", response.body
    end

    get notifications_path(tab: "attention", group: "stock-#{@northern.id}", **org)
    assert_select "#alert-group h2", text: "Northern Filtration: 2 low or out"
    assert_select "#group-alerts a", text: /Filter 0 is low/
    assert_select "#group-alerts a", text: /Loose is low/, count: 0
  end

  test "Order these drafts an order for that vendor's items only, and the alerts clear as it covers them" do
    other = @org.vendors.create!(name: "Acme")
    nut = low("Nut", vendor: other, reorder_quantity: 10)
    assert_difference -> { @org.purchase_orders.count }, 1 do
      perform_enqueued_jobs(only: StockAlertsJob) { post order_alerts_path(**org), params: { group: "stock-#{@northern.id}" } }
    end
    po = @org.purchase_orders.sole
    assert_redirected_to purchase_order_path(po, **org)
    assert_equal [ @northern.id, "draft" ], [ po.vendor_id, po.status ]
    assert_equal @filters.map(&:id).sort, po.lines.pluck(:item_id).sort
    assert_equal [ "on_order" ], @org.alerts.where(subject: @filters).distinct.pluck(:resolution), "an order covers them (ADR-074)"
    assert @org.alerts.open.exists?(subject: nut)
  end

  test "without purchase orders, a stock group leads to the shopping list at that vendor's store" do
    @org.update!(features: [])
    get notifications_path(tab: "attention", **org)
    assert_select "#alert-group-stock-#{@northern.id} a[href=?]", shopping_list_path(**org, anchor: "shop-#{@northern.id}"), text: /Shopping list/
    post order_alerts_path(**org), params: { group: "stock-#{@northern.id}" }
    assert_equal 0, @org.purchase_orders.count
  end

  test "only people who can order see Order these, and only people who manage items can dismiss" do
    viewer = add_member(@org, nil, "viewer")
    sign_in viewer.user
    get notifications_path(tab: "attention", **org)
    assert_select "#alert-group-stock-#{@northern.id}"
    assert_select "button", text: /Order these|Dismiss all/, count: 0
    patch dismiss_all_alerts_path(**org), params: { group: "stock-#{@northern.id}" }
    assert_equal 3, @org.alerts.open.count
    post order_alerts_path(**org), params: { group: "stock-#{@northern.id}" }
    assert_equal 0, @org.purchase_orders.count
  end

  test "Dismiss all dismisses the group, records who, and says they come back" do
    patch dismiss_all_alerts_path(**org), params: { group: "stock-#{@northern.id}" }
    assert_redirected_to notifications_path(tab: "attention", **org)
    assert_equal "2 alerts dismissed. Each comes back if it gets worse or happens again.", flash[:notice]
    assert_equal [ [ "dismissed", @user.id ] ], @org.alerts.where(subject: @filters).distinct.pluck(:status, :dismissed_by_id)
    assert @org.alerts.open.exists?(subject: @loose)
    event = AuditEvent.find_by!(action: "alerts.dismissed")
    assert_equal [ @user.id, 2, "stock-#{@northern.id}" ], [ event.user_id, event.data["count"], event.data["group"] ]

    follow_redirect!
    assert_match "Needs attention (1)", response.body
  end

  test "one dismissed alert stays on its group's page and doesn't come back the next day" do
    alert = @org.alerts.find_by!(subject: @filters.first)
    patch dismiss_alert_path(alert, **org), params: { group: "stock-#{@northern.id}" }
    assert_redirected_to notifications_path(tab: "attention", group: "stock-#{@northern.id}", **org)
    travel 1.day do
      Alerts::Evaluator.daily(@org)
      assert alert.reload.dismissed?
      assert_not @org.alerts.open.exists?(subject: @filters.first)
    end
  end

  test "Cleared today says how many cleared themselves and why, and lists them" do
    post_stock(@org, @owner, ledger_line(@loose, @shop, 10, "receipt"))
    Alerts::Evaluator.check_stock(@org, [ @loose.id ])
    get notifications_path(tab: "attention", **org)
    assert_select "#cleared-today", text: /Cleared today: 1.*1 back above the minimum/m
    get notifications_path(tab: "attention", cleared: "today", **org)
    assert_select "#cleared-alerts", text: /Loose is low.*Back above the minimum/m
  end

  test "Move before you buy shows on a group when another place can spare the stock" do
    van = create_location(@org, name: "Van")
    gloves = create_item(@org, name: "Gloves", vendor: @northern)
    stock!(gloves, @shop, 40, actor: @owner)
    stock!(gloves, van, 1, actor: @owner)
    @org.reorder_levels.create!(item: gloves, location: van, min_quantity: 5, reorder_quantity: 10)
    Alerts::Evaluator.check_stock(@org, [ gloves.id ])
    get notifications_path(tab: "attention", **org)
    assert_select "#alert-group-stock-#{@northern.id} a", text: /Move before you buy \(1\)/
    get notifications_path(tab: "attention", group: "stock-#{@northern.id}", **org)
    assert_select "#move-suggestions", text: /Gloves/
  end

  test "notification settings say alerts come as one summary per kind, and when they're held overnight" do
    get notification_settings_path(**org)
    assert_select "#how-alerts-are-sent", text: /one line for each kind/
    assert_select "#how-alerts-are-sent", text: /every 10 minutes at most, day and night\./
    @org.update!(alert_quiet_hours: true, alert_quiet_from: 22, alert_quiet_until: 0)
    get notification_settings_path(**org)
    assert_select "#how-alerts-are-sent", text: /every 10 minutes at most, and not between 10 pm and Midnight, when #{@org.name} holds them overnight\./
  end
end
