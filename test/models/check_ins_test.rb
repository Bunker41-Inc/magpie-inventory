require "test_helper"

# Getting-started emails (ADR-098): what's due when, and that each goes once, at 10 where its reader is, a week apart.
class CheckInsTest < ActiveSupport::TestCase
  # 10:20 in Toronto, when the hourly job runs at 20 past.
  MORNING = Time.utc(2026, 12, 10, 15, 20)

  setup do
    @env = ENV.to_h.slice("CHECK_IN_EMAILS")
    ENV["CHECK_IN_EMAILS"] = "1"
    ActionMailer::Base.deliveries.clear
  end

  teardown do
    ENV.delete("CHECK_IN_EMAILS")
    ENV.update(@env)
    travel_back
  end

  def new_org(days_ago, **attrs)
    travel_to(MORNING - days_ago.days) { setup_org(time_zone: "America/Toronto", **attrs) }
  end

  def due(org, now = MORNING) = CheckIns::Plan.new(org, now:).due.map { |d| [ d.user, d.kind ] }

  def run_at(now)
    travel_to(now) { perform_enqueued_jobs { CheckIns::Delivery.run(now:) } }
  end

  def sent = ActionMailer::Base.deliveries.map { |m| [ m.to.first, m.subject ] }

  def count!(org, status)
    org.stock_counts.create!(name: "Shelf", number: org.stock_counts.count + 1).tap { |count| count.update_column(:status, status) }
  end

  test "nothing in it after two days: how to get items in, to its owners" do
    org, owner, = new_org(1)
    assert_empty due(org)
    org, owner, = new_org(2)
    assert_equal [ [ owner, "items" ] ], due(org)
    create_item(org)
    assert_empty due(org)
  end

  test "items but no count started after a week; a draft or cancelled count doesn't count" do
    org, owner, = new_org(7)
    create_item(org)
    assert_equal [ [ owner, "first_count" ] ], due(org)
    count!(org, "draft")
    count!(org, "voided")
    assert_equal [ [ owner, "first_count" ] ], due(org)
    count!(org, "in_progress")
    assert_empty due(org)
  end

  test "an import that stopped or was left goes to whoever started it, first, and not once one has gone in" do
    org, owner, = new_org(5)
    manager = add_member(org, nil, "manager").user
    import = travel_to(MORNING - 2.days) { org.imports.create!(user: manager, filename: "stock.xlsx", status: "failed") }
    assert_equal [ [ manager, "import" ] ], due(org), "and not 'nothing in it': they're trying"
    import.update_columns(status: "validated", updated_at: MORNING - 3.hours)
    assert_empty due(org), "touched within the day: still at it"
    import.update_columns(updated_at: MORNING - 8.days)
    assert_empty due(org), "too long ago to be useful"
    import.update_columns(updated_at: MORNING - 2.days)
    org.imports.create!(user: owner, filename: "stock-fixed.xlsx", status: "completed")
    assert_empty due(org)
  end

  test "quiet: nothing set up, nobody else asked, and nobody back for a week; the last one" do
    org, owner, = new_org(9)
    owner.update_columns(current_sign_in_at: MORNING - 9.days)
    assert_equal [ [ owner, "items" ], [ owner, "quiet" ] ], due(org)
    session = UserSession.create!(user: owner, token_digest: SecureRandom.hex(16), last_seen_at: MORNING - 2.days)
    assert_equal [ [ owner, "items" ] ], due(org), "staying signed in counts as coming back"
    session.update_columns(last_seen_at: MORNING - 8.days)
    org.invitations.create!(email: "helper@example.com", role: org.roles.find_by!(key: "member"), invited_by: owner)
    assert_equal [ [ owner, "items" ] ], due(org), "they asked someone to help"
  end

  test "never for the demo, an organization being deleted, or after the first month" do
    org, = new_org(3, demo: true)
    assert_empty due(org)
    org, = new_org(3)
    org.update_columns(deletion_scheduled_at: MORNING + 14.days)
    assert_empty due(org)
    org, = new_org(31)
    assert_empty due(org)
  end

  test "sent at 10 where they are, once, one at a time, a week apart" do
    org, owner, = new_org(9)
    owner.update_columns(current_sign_in_at: MORNING - 9.days)
    run_at(MORNING - 1.hour)
    assert_empty sent, "9:20 in Toronto"
    run_at(MORNING)
    assert_equal [ [ owner.email, "Getting your items into Magpie" ] ], sent, "one, though 'quiet' is due too"
    assert_equal %w[items], CheckInEmail.where(user: owner).pluck(:kind)
    run_at(MORNING + 1.day)
    assert_equal 1, sent.size, "the next waits a week"
    run_at(MORNING + 7.days)
    assert_equal [ "Getting your items into Magpie", "Did Magpie fit what you needed?" ], sent.map(&:last)
    run_at(MORNING + 14.days)
    assert_equal 2, sent.size, "each kind once"
  end

  test "their own time zone, when they've chosen one" do
    org, owner, = new_org(3)
    owner.update!(time_zone: "Pacific Time (US & Canada)")
    run_at(MORNING)
    assert_empty sent
    run_at(MORNING + 3.hours)
    assert_equal 1, sent.size
  end

  test "not when turned off, unconfirmed, the team's own, or not switched on here" do
    org, owner, = new_org(3)
    CheckIns.choose!(owner, false)
    run_at(MORNING)
    assert_empty sent
    CheckIns.choose!(owner, true)
    owner.update_columns(confirmed_at: nil)
    run_at(MORNING)
    assert_empty sent
    owner.update_columns(confirmed_at: MORNING - 3.days, staff: true)
    run_at(MORNING)
    assert_empty sent
    owner.update_columns(staff: false)
    ENV.delete("CHECK_IN_EMAILS")
    run_at(MORNING)
    assert_empty sent
    ENV["CHECK_IN_EMAILS"] = "1"
    run_at(MORNING)
    assert_equal 1, sent.size
  end

  test "an invitation is reminded once, three days in, with a link that works beside the first" do
    org, owner, = new_org(10)
    create_item(org)
    count!(org, "completed")
    invitation = travel_to(MORNING - 3.days) { org.invitations.create!(email: "sam@example.com", role: org.roles.find_by!(key: "member"), invited_by: owner) }
    first = invitation.token
    run_at(MORNING - 1.day)
    assert_empty sent
    run_at(MORNING)
    assert_equal [ [ "sam@example.com", "Reminder: #{owner.name} invited you to #{org.name} on Magpie" ] ], sent
    reminder = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/invitations/([^\s]+)}, 1]
    travel_to(MORNING) do
      assert_equal invitation, Invitation.find_pending_by_token(reminder)
      assert_equal invitation, Invitation.find_pending_by_token(first), "the first link still works"
    end
    run_at(MORNING + 1.day)
    assert_equal 1, sent.size
    travel_to(MORNING) do
      invitation.revoke!
      assert_nil Invitation.find_pending_by_token(reminder)
    end
  end

  test "no reminder with less than a day left, or to someone who turned these off" do
    org, owner, = new_org(10)
    role = org.roles.find_by!(key: "member")
    travel_to(MORNING - 6.days - 12.hours) { org.invitations.create!(email: "late@example.com", role:, invited_by: owner) }
    CheckIns.choose!(create_user(email: "off@example.com"), false)
    travel_to(MORNING - 4.days) { org.invitations.create!(email: "off@example.com", role:, invited_by: owner) }
    run_at(MORNING)
    assert_empty sent.select { |to, _| to.in?(%w[late@example.com off@example.com]) }
  end

  test "invitations that ran out are told to whoever sent them, together, unless they're coming another way" do
    org, owner, = new_org(20)
    create_item(org)
    count!(org, "completed")
    role = org.roles.find_by!(key: "member")
    travel_to(MORNING - 8.days) do
      %w[a@example.com b@example.com c@example.com].each { |email| org.invitations.create!(email:, role:, invited_by: owner, reminded_at: Time.current) }
    end
    org.invitations.create!(email: "c@example.com", role:, invited_by: owner)
    run_at(MORNING)
    assert_equal [ [ owner.email, "2 invitations to #{org.name} ran out" ] ], sent
    body = ActionMailer::Base.deliveries.last.text_part.body.to_s
    assert_includes body, "a@example.com"
    assert_not_includes body, "c@example.com", "invited again"
    run_at(MORNING + 1.day)
    assert_equal 1, sent.size, "once"
  end

  test "the team's summary: who's new, how far each has got, and what went out" do
    org, owner, = new_org(3)
    use_case, business = Organization::USE_CASES.first
    org.update!(use_case:)
    newer, newer_owner, = new_org(0.5)
    create_item(newer)
    run_at(MORNING)
    summary = travel_to(MORNING + 1.hour) { CheckIns::Summary.new }
    assert summary.any?
    assert_equal [ newer, org ], summary.rows.map(&:organization)
    assert_equal [ newer ], summary.new_rows.map(&:organization)
    assert_equal [ [ "Getting your items in", owner.email ] ], summary.sent.map { |s| [ s.what, s.email ] }
    mail = CheckInMailer.with(summary:).summary
    assert_equal [ Brand.support_email ], mail.to
    assert_equal "Magpie signups: 1 new, 2 in their first month, 1 check-in sent", mail.subject
    text = mail.text_part.body.to_s
    assert_includes text, newer_owner.email
    assert_includes text, "1 item · no counts started · 1 person"
    assert_includes text, "#{org.name} · #{business} · set up"
    assert_includes text, "no items · no counts started · 1 person · not opened since signing up"
    assert_includes text, "Getting your items in: #{owner.email}"
    assert_not travel_to(MORNING + 40.days) { CheckIns::Summary.new.any? }
  end

  test "the scheduled jobs" do
    config = YAML.load(ERB.new(File.read(Rails.root.join("config/recurring.yml"))).result, aliases: true)
    assert_equal "CheckInsJob", config.dig("production", "check_ins", "class")
    assert_equal "every hour at minute 20", config.dig("production", "check_ins", "schedule")
    assert_equal "0 8 * * * America/Toronto", config.dig("production", "check_ins_summary", "schedule")
    ENV.delete("CHECK_IN_EMAILS")
    new_org(3)
    assert_no_emails { CheckInsSummaryJob.perform_now }
  end
end
