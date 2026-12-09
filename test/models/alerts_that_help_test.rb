require "test_helper"

# Alerts that clear themselves and stay dismissed while nothing changes, told in one line per kind (ADR-079).
class AlertsThatHelpTest < ActiveSupport::TestCase
  setup do
    travel_to Time.zone.parse("2026-12-08 17:00 UTC") # midday in Toronto: one clock for the whole test
    @org, @user, @owner = setup_org(time_zone: "Eastern Time (US & Canada)")
    @org.update!(features: %w[checkouts purchasing serials lots])
    @shop = create_location(@org, name: "Shop")
  end

  def alert(key) = @org.alerts.find_by!(dedupe_key: key)
  def check(item) = Alerts::Evaluator.check_stock(@org, [ item.id ])

  def low_item(name = "Bolts", **attrs)
    create_item(@org, name:, min_quantity: 5, **attrs).tap do |item|
      stock!(item, @shop, 3, actor: @owner)
      check(item)
    end
  end

  test "stock alerts clear themselves and say why" do
    restocked = low_item("Restocked")
    post_stock(@org, @owner, ledger_line(restocked, @shop, 10, "receipt"))
    check(restocked)
    assert_equal [ "resolved", "restocked", "Back above the minimum" ], alert("low_stock:#{restocked.id}").then { [ _1.status, _1.resolution, _1.resolution_label ] }

    no_minimum = low_item("No minimum")
    perform_enqueued_jobs(only: StockAlertsJob) { no_minimum.update!(min_quantity: nil) } # straight away, not tomorrow
    assert_equal "no_minimum", alert("low_stock:#{no_minimum.id}").resolution

    archived = low_item("Archived")
    perform_enqueued_jobs(only: StockAlertsJob) { archived.update!(archived_at: Time.current) }
    assert_equal "archived", alert("low_stock:#{archived.id}").resolution

    vendor = @org.vendors.create!(name: "Northern")
    ordered = low_item("Ordered", vendor:, reorder_quantity: 10)
    perform_enqueued_jobs(only: StockAlertsJob) { Purchasing::ReorderSuggestions.new(@org).create_drafts!(actor: @owner, item_ids: [ ordered.id ]) }
    Alerts::Evaluator.daily(@org)
    assert_equal "on_order", alert("low_stock:#{ordered.id}").resolution, "covered by an order (ADR-074)"
  end

  test "low becoming out of stock replaces the alert, and the old one isn't counted as cleared" do
    bolts = low_item
    post_stock(@org, @owner, ledger_line(bolts, @shop, -3, "usage"))
    check(bolts)
    assert_equal "superseded", alert("low_stock:#{bolts.id}").resolution
    assert alert("out_of_stock:#{bolts.id}").open?
    assert_empty Alert.where(organization: @org).cleared_since(Time.current.beginning_of_day)

    post_stock(@org, @owner, ledger_line(bolts, @shop, 20, "receipt"))
    check(bolts)
    assert_equal [ "restocked" ], Alert.where(organization: @org).cleared_since(Time.current.beginning_of_day).pluck(:resolution)
  end

  test "a dismissed alert stays dismissed while nothing changes, and comes back when it gets worse or happens again" do
    bolts = low_item
    low = alert("low_stock:#{bolts.id}")
    low.update!(status: "dismissed", dismissed_by: @user, dismissed_at: Time.current)

    post_stock(@org, @owner, ledger_line(bolts, @shop, -1, "usage")) # still low
    check(bolts)
    Alerts::Evaluator.daily(@org)
    assert_equal [ low ], @org.alerts.current.to_a, "not raised again, tomorrow or at the next stock change"
    assert_empty @org.alerts.open

    post_stock(@org, @owner, ledger_line(bolts, @shop, -2, "usage")) # worse: out of stock
    check(bolts)
    assert_equal [ "out_of_stock" ], @org.alerts.open.pluck(:kind)

    post_stock(@org, @owner, ledger_line(bolts, @shop, 20, "receipt"))
    check(bolts)
    assert_empty @org.alerts.current, "restocked clears dismissed alerts too"

    post_stock(@org, @owner, ledger_line(bolts, @shop, -18, "usage")) # low again: it happened again
    check(bolts)
    assert_equal [ "low_stock" ], @org.alerts.open.pluck(:kind)
  end

  test "a dismissal carries over when it gets better: dismissed while out, it stays quiet once only low" do
    bolts = create_item(@org, name: "Bolts", min_quantity: 5) # none in stock
    check(bolts)
    out = alert("out_of_stock:#{bolts.id}")
    out.update!(status: "dismissed", dismissed_by: @user, dismissed_at: Time.current)

    post_stock(@org, @owner, ledger_line(bolts, @shop, 2, "receipt"))
    check(bolts)
    low = alert("low_stock:#{bolts.id}")
    assert low.dismissed?
    assert_equal @user, low.dismissed_by
    assert_not_nil low.notified_at, "nobody is told about an alert that starts dismissed"
    assert_empty @org.alerts.open
  end

  test "lot alerts clear when the lot is used up, its date moves, or it expires (replaced)" do
    milk = create_item(@org, name: "Milk", track_lots: true)
    lot = milk.lots.create!(organization: @org, number: "L1", expires_on: Date.current + 2)
    post_stock(@org, @owner, ledger_line(milk, @shop, 4, lot:))
    Alerts::Evaluator.daily(@org)
    assert alert("lot:#{lot.id}:expiring").open?

    travel 3.days do
      Alerts::Evaluator.daily(@org)
      assert_equal "superseded", alert("lot:#{lot.id}:expiring").resolution
      assert alert("lot:#{lot.id}:expired").open?
      post_stock(@org, @owner, ledger_line(milk, @shop, -4, "expired", lot:))
      check(milk)
      assert_equal "used_up", alert("lot:#{lot.id}:expired").resolution, "thrown out: cleared at once"
    end

    cheese = create_item(@org, name: "Cheese", track_lots: true)
    later = cheese.lots.create!(organization: @org, number: "C1", expires_on: Date.current + 2)
    post_stock(@org, @owner, ledger_line(cheese, @shop, 4, lot: later))
    Alerts::Evaluator.daily(@org)
    later.update!(expires_on: Date.current + 60)
    Alerts::Evaluator.daily(@org)
    assert_equal "rescheduled", alert("lot:#{later.id}:expiring").resolution
  end

  test "check-out alerts clear when it's returned, lost, or given more time" do
    worker = @org.people.create!(name: "Sam")
    rope = create_item(@org, name: "Rope")
    stock!(rope, @shop, 10, actor: @owner)
    check_out = lambda do |key|
      form = Checkouts::CheckOut.new(organization: @org, actor: @owner, item: rope, location: @shop, person: worker, quantity: "1", due_at: 1.day.ago, idempotency_key: key)
      assert form.save, form.errors.full_messages.to_sentence
      form.checkout
    end
    returned, lost, extended = check_out.("a"), check_out.("b"), check_out.("c")
    Alerts::Evaluator.daily(@org)
    assert_equal 3, @org.alerts.open.where(kind: "checkout_overdue").count

    assert Checkouts::CheckIn.new(checkout: returned, actor: @owner, location: @shop, quantity: "1", idempotency_key: "r").save
    assert Checkouts::CheckIn.new(checkout: lost, actor: @owner, quantity: "1", outcome: "lost", idempotency_key: "l").save
    extended.update!(due_at: 3.days.from_now)
    assert_equal({ "returned" => "returned", "lost" => "lost", "extended" => "rescheduled" },
                 { "returned" => returned, "lost" => lost, "extended" => extended }.transform_values { alert("checkout:#{_1.id}:overdue").resolution })
  end

  test "maintenance alerts clear when it's done or the unit is gone" do
    saw = create_item(@org, name: "Saw", item_type: "equipment", serialized: true)
    done = saw.item_units.create!(organization: @org, serial_number: "S1", status: "in_stock", location: @shop, maintenance_due_on: Date.current - 1)
    gone = saw.item_units.create!(organization: @org, serial_number: "S2", status: "in_stock", location: @shop, maintenance_due_on: Date.current - 1)
    Alerts::Evaluator.daily(@org)
    assert_equal 2, @org.alerts.open.where(kind: "maintenance_due").count

    done.update!(maintenance_due_on: Date.current + 90)
    gone.update!(status: "retired", location: nil)
    assert_equal %w[maintained not_in_stock], [ done, gone ].map { |unit| @org.alerts.find_by!(subject: unit).resolution }
  end

  test "count alerts clear when the count is finished, reviewed, or given a later date" do
    stock!(create_item(@org, name: "Tape"), @shop, 2, actor: @owner)
    late, moved = %w[Late Moved].map do |name|
      form = Counts::Create.new(organization: @org, actor: @owner, name:, due_on: Date.current - 1)
      assert form.save, form.errors.full_messages.to_sentence
      form.count
    end
    Alerts::Evaluator.daily(@org)
    assert_equal 2, @org.alerts.open.where(kind: "count_overdue").count

    moved.update!(due_on: Date.current + 3)
    assert_equal "rescheduled", alert("count:#{moved.id}:overdue").resolution

    Counts::Start.call(count: late, actor: @owner) if late.draft?
    Counts::Workflow.submit!(count: late.reload, actor: @owner)
    assert alert("count_review:#{late.id}").open?
    Counts::Complete.call(count: late.reload, actor: @owner, uncounted_policy: "keep")
    assert_equal [ "finished", "reviewed" ], [ alert("count:#{late.id}:overdue").resolution, alert("count_review:#{late.id}").resolution ]
  end

  test "Cleared today counts what cleared since the start of the day, by why" do
    bolts = low_item
    post_stock(@org, @owner, ledger_line(bolts, @shop, 10, "receipt"))
    check(bolts)
    groups = Alerts::Groups.new(@org, membership: @owner)
    assert_equal({ "restocked" => 1 }, groups.cleared(Time.current.beginning_of_day).group(:resolution).count)
    travel 1.day do
      assert_empty Alerts::Groups.new(@org, membership: @owner).cleared(Time.current.beginning_of_day)
    end
  end

  test "Needs attention groups low and out of stock by vendor, with counts, only where each person can see" do
    northern, acme = @org.vendors.create!(name: "Northern Filtration"), @org.vendors.create!(name: "Acme")
    van = create_location(@org, name: "Van")
    2.times { |i| low_item("Filter #{i}", vendor: northern) }
    out = create_item(@org, name: "Gasket", min_quantity: 2, vendor: northern) # none in stock
    check(out)
    low_item("Nut", vendor: acme)
    low_item("Loose")
    gloves = create_item(@org, name: "Gloves", vendor: acme)
    stock!(gloves, van, 1, actor: @owner)
    @org.reorder_levels.create!(item: gloves, location: van, min_quantity: 3)
    check(gloves)

    groups = Alerts::Groups.new(@org, membership: @owner).all
    assert_equal [ "stock-#{northern.id}", "stock-#{acme.id}", "stock-none" ], groups.map(&:key), "most out first, then most alerts"
    assert_equal [ [ 3, 1 ], [ 2, 0 ], [ 1, 0 ] ], groups.map { [ _1.count, _1.out ] }
    assert_equal "Northern Filtration: 3 low or out", groups.first.title

    shop_only = add_member(@org, nil, "manager", locations: [ @shop ])
    acme_group = Alerts::Groups.new(@org, membership: shop_only).find("stock-#{acme.id}")
    assert_equal 1, acme_group.count, "the van's minimum isn't theirs to see"
  end

  test "Dismiss all dismisses one group, by this person, and each comes back if it gets worse" do
    northern = @org.vendors.create!(name: "Northern")
    filters = 2.times.map { |i| low_item("Filter #{i}", vendor: northern) }
    other = low_item("Other")
    groups = Alerts::Groups.new(@org, membership: @owner)
    assert_equal 2, groups.dismiss!(groups.find("stock-#{northern.id}"), by: @user)
    assert_equal [ @user.id ], @org.alerts.where(status: "dismissed").distinct.pluck(:dismissed_by_id)
    assert_equal [ "low_stock:#{other.id}" ], @org.alerts.open.pluck(:dedupe_key)

    post_stock(@org, @owner, ledger_line(filters.first, @shop, -3, "usage"))
    check(filters.first)
    assert_equal [ "out_of_stock:#{filters.first.id}" ], @org.alerts.open.where.not(id: alert("low_stock:#{other.id}")).pluck(:dedupe_key)
  end

  test "people are told once, in one line per kind, with how many and what to do" do
    vendor = @org.vendors.create!(name: "Northern")
    3.times { |i| low_item("Filter #{i}", vendor:) }
    check(create_item(@org, name: "Gasket", min_quantity: 2, vendor:)) # none in stock
    manager = add_member(@org, nil, "manager")
    viewer = add_member(@org, nil, "viewer")
    member = add_member(@org, nil, "member")
    assert_equal 0, Notification.count, "nothing is sent while stock changes"

    Alerts::Summary.deliver(@org)
    Alerts::Summary.deliver(@org)
    sent = Notification.where(user: manager.user).sole
    assert_equal [ "low_stock", "4 items went low or out of stock", "1 out of stock · Order these", "/purchase_orders/reorder", 4 ],
                 [ sent.kind, sent.title, sent.body, sent.url_path, sent.alerts_count ]
    assert_equal "1 out of stock · See what's low", Notification.find_by!(user: member.user).body, "members can't order"
    assert_equal "/notifications?tab=attention", Notification.find_by!(user: member.user).url_path
    assert_not Notification.exists?(user: viewer.user), "viewers don't look after stock"
  end

  test "alerts are told at night unless the organization holds them overnight, on its own clock" do
    add_member(@org, nil, "manager")
    night = Time.zone.parse("2026-12-09 04:00 UTC") # 11 pm in Toronto
    low_item("Filter")
    assert_not_empty Alerts::Summary.deliver(@org, now: night), "off unless chosen: a night shift hears at once"

    @org.update!(alert_quiet_hours: true) # 9 pm to 7 am to start with
    low_item("Belt")
    assert_empty Alerts::Summary.deliver(@org, now: night), "held overnight"
    assert_empty Alerts::Summary.deliver(@org, now: Time.zone.parse("2026-12-09 11:59 UTC")), "6:59 am in Toronto"
    assert_not_empty Alerts::Summary.deliver(@org, now: Time.zone.parse("2026-12-09 12:00 UTC")), "7 am: told together"

    @org.update!(alert_quiet_from: 13, alert_quiet_until: 14) # hours that don't cross midnight
    assert Alerts::Summary.quiet?(@org, Time.zone.parse("2026-12-08 18:30 UTC"))
    assert_not Alerts::Summary.quiet?(@org, Time.zone.parse("2026-12-08 19:00 UTC"))
    @org.update!(alert_quiet_from: 9, alert_quiet_until: 9)
    assert_not Alerts::Summary.quiet?(@org, Time.zone.parse("2026-12-08 14:30 UTC")), "the same hour twice is never quiet"
  end

  test "without purchase orders, the low stock line leads to the shopping list" do
    @org.update!(features: @org.features - %w[purchasing])
    vendor = @org.vendors.create!(name: "Northern")
    2.times { |i| low_item("Filter #{i}", vendor:) }
    manager = add_member(@org, nil, "manager")
    Alerts::Summary.deliver(@org)
    sent = Notification.where(user: manager.user).sole
    assert_equal [ "Shopping list", "/shopping-list" ], [ sent.body, sent.url_path ], "what to buy, by store (ADR-080)"
  end

  test "one new alert keeps its own words" do
    bolts = low_item
    sent = Alerts::Summary.deliver(@org, force: true).sole
    assert_equal [ "Bolts is low", "3 ea left (minimum 5 ea) · Order it", "/items/#{bolts.id}", 1 ], [ sent.title, sent.body, sent.url_path, sent.alerts_count ]
  end

  test "stock covered by an order, cleared or dismissed before the summary is never told" do
    vendor = @org.vendors.create!(name: "Northern")
    ordered = low_item("Ordered", vendor:, reorder_quantity: 10)
    restocked = low_item("Restocked")
    dismissed = low_item("Dismissed")
    perform_enqueued_jobs(only: StockAlertsJob) { Purchasing::ReorderSuggestions.new(@org).create_drafts!(actor: @owner, item_ids: [ ordered.id ]) }
    check(ordered)
    post_stock(@org, @owner, ledger_line(restocked, @shop, 10, "receipt"))
    check(restocked)
    alert("low_stock:#{dismissed.id}").update!(status: "dismissed", dismissed_by: @user, dismissed_at: Time.current)

    assert_empty Alerts::Summary.deliver(@org, force: true)
    assert_equal 0, Notification.count
  end

  test "with quiet hours on, alerts at night wait for the morning, on the organization's clock" do
    @org.update!(alert_quiet_hours: true)
    low_item
    travel_to Time.zone.parse("2026-12-09 03:00 UTC") do # 10 pm in Toronto
      assert Alerts::Summary.quiet?(@org)
      assert_empty Alerts::Summary.deliver(@org)
    end
    travel_to Time.zone.parse("2026-12-09 12:30 UTC") do # 7:30 am
      assert_equal 1, Alerts::Summary.deliver(@org).size
    end
  end

  test "summaries follow each person's notification settings" do
    low_item
    @owner.update!(notification_preferences: { "low_stock" => [] })
    assert_empty Alerts::Summary.deliver(@org, force: true)
  end

  test "an overdue check-out is told to who has it and who checked it out, not to everyone" do
    holder = add_member(@org, nil, "member")
    worker = @org.people.create!(name: "Sam", user: holder.user)
    rope = create_item(@org, name: "Rope")
    stock!(rope, @shop, 5, actor: @owner)
    assert Checkouts::CheckOut.new(organization: @org, actor: @owner, item: rope, location: @shop, person: worker, quantity: "1", due_at: 1.day.ago, idempotency_key: "k").save
    viewer = add_member(@org, nil, "viewer")
    Alerts::Evaluator.daily(@org)
    Alerts::Summary.deliver(@org, force: true)
    assert Notification.exists?(user: holder.user, kind: "checkout_due")
    assert Notification.exists?(user: @user, kind: "checkout_due")
    assert_not Notification.exists?(user: viewer.user)
  end

  test "the summary job runs every ten minutes for organizations with alerts nobody was told about" do
    low_item
    other, = setup_org
    assert_equal "every 10 minutes", YAML.load_file(Rails.root.join("config/recurring.yml"), aliases: true).dig("production", "alert_summary", "schedule")
    AlertSummaryJob.perform_now
    assert_equal [ @user.id ], Notification.distinct.pluck(:user_id)
    assert_not_nil alert(@org.alerts.sole.dedupe_key).notified_at
    assert_no_difference(-> { Notification.count }) { AlertSummaryJob.perform_now }
    assert_empty other.alerts
  end

  test "the daily email has one line per kind, with how many and what to do" do
    lines = Notifications.digest_lines([
      Notification.new(kind: "low_stock", title: "3 items went low or out of stock", url_path: "/purchase_orders/reorder", alerts_count: 3, created_at: 1.hour.ago),
      Notification.new(kind: "low_stock", title: "Bolts is low", url_path: "/items/1", alerts_count: 1, created_at: 2.hours.ago),
      Notification.new(kind: "approval_needed", title: "PO-1 needs approval", body: "From Northern", url_path: "/purchase_orders/1", created_at: 3.hours.ago)
    ])
    assert_equal 2, lines.size
    stock = lines.find { _1.text.include?("low") }
    assert_match(/\A4 /, stock.text)
    assert_equal [ "Order these", "/purchase_orders/reorder" ], [ stock.action, stock.path ]
    approval = lines.find { _1.text == "PO-1 needs approval" }
    assert_equal [ "From Northern", "/purchase_orders/1" ], [ approval.detail, approval.path ]
  end
end
