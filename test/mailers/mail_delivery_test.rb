require "test_helper"

# Renders and delivers every email the app sends. Flow tests only assert that
# mail is *enqueued*; this catches errors that happen when a job renders it.
class MailDeliveryTest < ActionMailer::TestCase
  setup do
    @org, @user, = setup_org
    @from = Mail::Address.new(Brand.mailer_from).address
  end

  test "Devise emails render with the brand sender" do
    unconfirmed = create_user(confirmed: false)
    mails = [
      Devise::Mailer.confirmation_instructions(unconfirmed, "confirm-token"),
      Devise::Mailer.reset_password_instructions(@user, "reset-token"),
      Devise::Mailer.unlock_instructions(@user, "unlock-token"),
      Devise::Mailer.password_change(@user),
      Devise::Mailer.email_changed(@user)
    ]
    assert_emails(mails.size) { mails.each(&:deliver_now) }
    mails.each do |mail|
      assert_equal [ @from ], mail.from, mail.subject
      assert_predicate mail.body.encoded, :present?
    end
    assert_includes ActionMailer::Base.deliveries.first.body.encoded, "confirm-token"
  end

  test "Devise emails are delivered by the background job" do
    unconfirmed = create_user(confirmed: false)
    perform_enqueued_jobs { unconfirmed.send_confirmation_instructions }
    assert_equal [ unconfirmed.email ], ActionMailer::Base.deliveries.last.to
  end

  test "invitation email links to acceptance with the raw token" do
    invitation = @org.invitations.create!(email: "new-person@example.com", role: @org.roles.find_by!(key: "member"), invited_by: @user)
    mail = InvitationMailer.with(invitation:, token: invitation.token).invite
    assert_emails(1) { mail.deliver_now }
    assert_equal [ "new-person@example.com" ], mail.to
    assert_includes mail.body.encoded, invitation.token
  end

  test "notification emails link into the organization" do
    notification = Notification.create!(organization: @org, user: @user, kind: "low_stock", title: "Gloves are low", url_path: "/items")
    single = NotificationMailer.with(notification:).single
    digest = NotificationMailer.with(user: @user, organization: @org, notifications: [ notification ]).digest
    assert_emails(2) { [ single, digest ].each(&:deliver_now) }
    assert_includes single.body.encoded, "/o/#{@org.slug}/items"
    assert_includes digest.body.encoded, "Gloves are low"
  end

  test "deletion scheduled email renders" do
    @org.update!(deletion_scheduled_at: 14.days.from_now, deletion_requested_by: @user)
    mail = OrganizationMailer.with(organization: @org, user: @user).deletion_scheduled
    assert_emails(1) { mail.deliver_now }
    assert_equal [ @user.email ], mail.to
    assert_includes mail.body.encoded, "/o/#{@org.slug}/exports"
  end
end
