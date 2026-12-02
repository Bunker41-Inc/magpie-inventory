require "test_helper"

# Error tracking in our own database (solid_errors, ADR-037): errors are
# recorded with who and where by id, staff with two-factor sign-in read them,
# nobody else can, and fixed ones are cleared after 90 days.
class ErrorReportsTest < ActionDispatch::IntegrationTest
  setup do
    @staff = create_user(name: "Sam Support")
    @staff.update!(staff: true, otp_secret: "JBSWY3DPEHPK3PXP", otp_enabled_at: Time.current)
  end

  def report(message = "Something broke")
    Rails.error.report(RuntimeError.new(message), handled: true, context: { user_id: @staff.id })
  end

  test "the tables are in place and a reported error is recorded without form contents" do
    assert SolidErrors.migrated?
    assert_difference -> { SolidErrors::Error.count } => 1, -> { SolidErrors::Occurrence.count } => 1 do
      report
    end
    occurrence = SolidErrors::Occurrence.last
    assert_equal @staff.id, occurrence.context["user_id"]
    assert_nil occurrence.context["params"]
  end

  test "staff with two-factor sign-in can read error reports; nobody else can" do
    report("Count total went negative")
    get "/support/errors"
    assert_redirected_to new_user_session_path

    org, user, = setup_org
    sign_in user
    get "/support/errors"
    assert_response :not_found

    @staff.update!(otp_enabled_at: nil)
    sign_in @staff
    get "/support/errors"
    assert_response :not_found

    @staff.update!(otp_enabled_at: Time.current)
    get "/support/errors"
    assert_response :success
    assert_match "Count total went negative", response.body
    assert org # an ordinary owner was refused above
  end

  test "with emails on, an error emails once when it's new and again when it comes back after a fix, not each time" do
    SolidErrors.send_emails = true
    SolidErrors.email_to = "support@example.com"
    assert_enqueued_emails(1) { 3.times { report("Same problem") } }

    SolidErrors::Error.last.update!(resolved_at: Time.current)
    assert_enqueued_emails(1) { 2.times { report("Same problem") } }
  ensure
    SolidErrors.send_emails = nil
    SolidErrors.email_to = nil
  end

  test "reports for fixed problems are cleared once they're more than 90 days old" do
    old_fixed = travel_to(100.days.ago) { report("Old and fixed"); SolidErrors::Error.last }
    old_fixed.update!(resolved_at: 95.days.ago)
    travel_to(100.days.ago) { report("Old but still open") }
    report("New and fixed")
    SolidErrors::Error.last.update!(resolved_at: Time.current)

    ErrorReportCleanupJob.perform_now
    assert_equal [ "New and fixed", "Old but still open" ], SolidErrors::Error.order(:message).pluck(:message)
  end
end
