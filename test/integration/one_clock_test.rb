require "test_helper"

# One clock (DisplayZone): every screen, email, API answer and background job shows a time in the person's own zone if
# they picked one in Your account, else the organization's, else UTC. Business days stay on the organization's.
class OneClockTest < ActionDispatch::IntegrationTest
  # 01:16 UTC on December 9 is 8:16 PM on December 8 in Toronto and 5:16 PM in Los Angeles.
  EVENING = Time.utc(2026, 12, 9, 1, 16)

  setup do
    @org, @user, @owner = setup_org(time_zone: "America/Toronto")
    @shelf = create_location(@org, name: "Shelf")
    @milk = create_item(@org, name: "Whole milk")
  end

  def org = { script_name: "/o/#{@org.slug}" }

  # The ledger reads the database's clock (Inventory::Clock), which travel_to doesn't move.
  def at(time, &)
    clock = Inventory::Clock.method(:now)
    Inventory::Clock.define_singleton_method(:now) { time.in_time_zone }
    travel_to(time, &)
  ensure
    Inventory::Clock.define_singleton_method(:now, clock)
  end

  test "a business whose people haven't picked a zone sees its own evening, not tomorrow in UTC" do
    at EVENING do
      sign_in @user
      get dashboard_path(org)
      assert_select "h1", /Good evening/

      post stock_counts_path(org), params: { stock_count: { scope_kind: "everything", start_now: "1" } }
      assert_equal "Count – December 8, 2026", @org.stock_counts.sole.name, "named for the business's today"

      txn = stock!(@milk, @shelf, 12).stock_transaction
      get stock_transaction_path(txn, **org)
      assert_select "p", text: /December 8, 2026 20:16/
    end
  end

  test "someone who picked their own zone sees it on every screen, Use stock's list and Activity alike" do
    @user.update!(time_zone: "America/Los_Angeles")
    at EVENING do
      stock!(@milk, @shelf, 12)
      used = post_stock(@org, @owner, ledger_line(@milk, @shelf, -2, "usage"))
      sign_in @user
      get usage_path(org)
      assert_select "time", text: "5:16 PM"
      get stock_transaction_path(used.stock_transaction, **org)
      assert_select "p", text: /December 8, 2026 17:16/
    end
  end

  test "the API answers on the person's clock" do
    @user.update!(time_zone: "America/Los_Angeles")
    token = ApiToken.issue!(organization: @org, user: @user, name: "Phone", scopes: %w[read])
    travel_to EVENING do
      get "/api/v1/summary", headers: { "Authorization" => "Bearer #{token.token}" }
      assert_response :success
      assert_equal "2026-12-08T17:16:00-08:00", response.parsed_body["generated_at"]
    end
  end

  test "emails follow the person they're for" do
    @org.update_columns(deletion_scheduled_at: Time.utc(2026, 12, 9, 3, 0)) # 10 PM on December 8 in Toronto
    mail = OrganizationMailer.with(organization: @org, user: @user).deletion_scheduled
    assert_match "deleted on December 8, 2026", mail.subject

    @user.update!(time_zone: "Asia/Tokyo")
    mail = OrganizationMailer.with(organization: @org, user: @user.reload).deletion_scheduled
    assert_match "deleted on December 9, 2026", mail.subject, "her own zone, where it's already the 9th"

    travel_to EVENING do
      @user.update!(time_zone: nil)
      feedback = FeedbackMailer.with(user: @user.reload, organization: @org, role: "Owner", message: "Hello").feedback
      assert_match "December 8, 2026 20:16 (EST)", feedback.text_part.body.decoded
    end
  end

  test "recurring counts run on the organization's calendar and are named for its day" do
    template = @org.count_templates.create!(name: "Daily", frequency: "daily", interval: 1, next_run_on: Date.new(2026, 12, 9), created_by: @user)
    travel_to Time.utc(2026, 12, 9, 4, 5) do # 11:05 PM on December 8 in Toronto
      RecurringCountsJob.perform_now
      assert_empty @org.stock_counts, "not before the business's December 9 starts"
    end
    travel_to Time.utc(2026, 12, 9, 5, 5) do # 12:05 AM on December 9
      RecurringCountsJob.perform_now
      assert_equal "Daily – December 9, 2026", @org.stock_counts.sole.name
      assert_equal Date.new(2026, 12, 10), template.reload.next_run_on
    end

    tokyo, tokyo_user, = setup_org(time_zone: "Asia/Tokyo")
    tokyo.count_templates.create!(name: "Daily", frequency: "daily", interval: 1, next_run_on: Date.new(2026, 12, 10), created_by: tokyo_user)
    travel_to Time.utc(2026, 12, 9, 15, 5) do # 12:05 AM on December 10 in Tokyo, still the 9th in UTC
      RecurringCountsJob.perform_now
      assert_equal "Daily – December 10, 2026", tokyo.stock_counts.sole.name
    end
  end

  test "daily alerts go by the business's today" do
    form = Counts::Create.new(organization: @org, actor: @owner, name: "Shelf count", due_on: Date.new(2026, 12, 8))
    assert form.save
    travel_to Time.utc(2026, 12, 9, 4, 0) do # 11 PM on December 8 in Toronto: due today, not late
      DailyAlertsJob.perform_now
      assert_not Alert.open.exists?(organization: @org, kind: "count_overdue")
    end
    travel_to Time.utc(2026, 12, 9, 6, 0) do # 1 AM on December 9
      DailyAlertsJob.perform_now
      assert Alert.open.exists?(organization: @org, kind: "count_overdue")
    end
  end

  test "an export is written on the clock of the person who asked for it" do
    @user.update!(time_zone: "America/Los_Angeles")
    travel_to EVENING do
      AuditEvent.create!(organization: @org, user: @user, action: "location.created", auditable: @shelf)
      export = @org.exports.create!(user: @user, kind: "audit_log", format: "csv")
      ExportJob.perform_now(export)
      assert export.reload.completed?, export.error
      assert_match "2026-12-08T17:16:00-08:00", export.file.download
      assert_match "-2026-12-08.csv", export.file.filename.to_s
    end
  end
end
