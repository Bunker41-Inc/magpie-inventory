require "test_helper"

# Email summaries: daily, weekly (Mondays) and monthly (the 1st), by the
# organization's calendar, each notification emailed once.
class NotificationDigestsTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @org, @user, @owner = setup_org
    @org.update!(time_zone: "America/Toronto")
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def member_with(frequency)
    add_member(@org, nil, "member").tap { |m| m.update!(notification_preferences: { "email_frequency" => frequency }) }
  end

  def notify(*memberships) = Alerts::Notifier.deliver(organization: @org, users: memberships.map(&:user), kind: "low_stock", title: "Gloves is low")

  test "settings offer weekly and monthly summaries" do
    sign_in @user
    get notification_settings_path(org)
    assert_select "input[type=radio][name=email_frequency][value=weekly]"
    assert_select "input[type=radio][name=email_frequency][value=monthly]"
    patch notification_settings_path(org), params: { email_frequency: "weekly" }
    assert_equal "weekly", @owner.reload.notification_preferences["email_frequency"]
    patch notification_settings_path(org), params: { email_frequency: "hourly" }
    assert_equal "immediate", @owner.reload.notification_preferences["email_frequency"]
  end

  test "each summary goes on its day, covers its period, and never repeats a notification" do
    daily, weekly, monthly, immediate = %w[daily weekly monthly immediate].map { |f| member_with(f) }
    monday = Time.zone.parse("2026-11-23 18:00") # 13:00 in Toronto; the next day is not the 1st
    travel_to(monday - 3.days) { notify(daily, weekly, monthly) }
    assert_equal 0, Notification.where(user: [ daily, weekly, monthly ].map(&:user)).where.not(emailed_at: nil).count, "digest people aren't emailed straight away"
    assert_enqueued_emails(1) { notify(immediate) }

    travel_to(monday - 3.days + 1.hour) { assert_enqueued_emails(1) { NotificationDigestJob.perform_now } } # Friday: the daily one
    assert Notification.where(user: daily.user).all?(&:emailed_at)

    travel_to(monday) { assert_enqueued_emails(1) { NotificationDigestJob.perform_now } } # Monday: the weekly one, covering Friday
    assert Notification.where(user: weekly.user).all?(&:emailed_at)
    assert Notification.where(user: monthly.user).none?(&:emailed_at)

    travel_to(monday + 1.day) { assert_no_enqueued_emails { NotificationDigestJob.perform_now } }

    first = Time.zone.parse("2026-12-01 18:00")
    travel_to(first) { assert_enqueued_emails(1) { NotificationDigestJob.perform_now } } # monthly
    assert Notification.where(user: monthly.user).all?(&:emailed_at)
  end

  test "a summary only has the kinds ticked for email" do
    daily = member_with("daily")
    daily.update!(notification_preferences: daily.notification_preferences.merge("low_stock" => %w[in_app]))
    notify(daily)
    Alerts::Notifier.deliver(organization: @org, users: [ daily.user ], kind: "approval_needed", title: "PO-1 needs approval")
    assert_enqueued_email_with(NotificationMailer, :digest, params: ->(params) { params[:notifications].map(&:title) == [ "PO-1 needs approval" ] }) do
      NotificationDigestJob.perform_now
    end
    assert_nil Notification.find_by!(user: daily.user, kind: "low_stock").emailed_at
  end

  test "the day is the organization's day" do
    late_sunday_utc = Time.zone.parse("2026-11-30 03:00") # Monday in UTC, still Sunday in Toronto
    assert_not NotificationDigestJob.due?("weekly", @org, late_sunday_utc)
    assert NotificationDigestJob.due?("weekly", @org, late_sunday_utc + 6.hours)
    assert NotificationDigestJob.due?("monthly", @org, Time.zone.parse("2026-12-01 17:00"))
    assert_not NotificationDigestJob.due?("immediate", @org)
  end

  test "the email has one line per kind, with how many and what to do (ADR-079)" do
    daily = member_with("daily")
    deliver = ->(title, count, path) { Alerts::Notifier.deliver(organization: @org, users: [ daily.user ], kind: "low_stock", title:, url_path: path, alerts_count: count) }
    deliver.("3 items went low or out of stock", 3, "/purchase_orders/reorder")
    deliver.("Bolts is low", 1, "/items/1")
    Alerts::Notifier.deliver(organization: @org, users: [ daily.user ], kind: "approval_needed", title: "PO-1 needs approval", url_path: "/purchase_orders/1")
    mail = NotificationMailer.with(user: daily.user, organization: @org, notifications: Notification.where(user: daily.user).to_a).digest
    text = mail.text_part.body.to_s
    assert_equal 2, text.lines.count { _1.start_with?("- ") }
    assert_match %r{- 4 items went low or out of stock · Order these: http\S*/o/#{@org.slug}/purchase_orders/reorder}, text
    assert_match %r{- PO-1 needs approval · Open: http\S*/o/#{@org.slug}/purchase_orders/1}, text
    assert_equal 2, Nokogiri::HTML(mail.html_part.body.to_s).css("li").size
  end

  test "the weekly email says it's the week's summary" do
    weekly = member_with("weekly")
    notify(weekly)
    mail = NotificationMailer.with(user: weekly.user, organization: @org, notifications: Notification.where(user: weekly.user).to_a, frequency: "weekly").digest
    assert_match "Your weekly", mail.subject
    assert_match "this week's summary", mail.text_part.body.to_s
  end
end
