require "test_helper"

# Deleting your account removes what the Privacy Policy says it does, straight away: name, email, password, two-step
# sign-in, photo and the signed-in devices with their IP addresses and browsers. An organization is never left with
# nobody who can manage or delete it. Signed-out devices are forgotten after 30 days.
class AccountDeletionTest < ActionDispatch::IntegrationTest
  PASSWORD = "correct horse battery"

  setup do
    @org, @user, = setup_org
    @partner = create_user
    add_member(@org, @partner, "owner")
  end

  test "removes personal details, photo and every signed-in device, and keeps the history as Deleted user" do
    @user.avatar.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "me.png", content_type: "image/png")
    @user.update!(otp_secret: "JBSWY3DPEHPK3PXP", otp_enabled_at: Time.current)
    UserSession.start!(@user) # another device
    token = ApiToken.issue!(organization: @org, user: @user, name: "Shop scanner", scopes: %w[read])
    sign_in @user

    delete account_path, params: { password: PASSWORD }
    assert_redirected_to root_path
    @user.reload
    assert_equal "Deleted user", @user.name
    assert @user.anonymized?
    assert_nil @user.otp_secret
    assert_not @user.avatar.attached?
    assert_equal 0, UserSession.where(user: @user).count, "no IP addresses or browsers are kept"
    assert token.reload.revoked_at, "API tokens are revoked, and stay as the organization's record"
    assert_equal 0, @user.memberships.count
  end

  test "the only owner of an organization hands it over or deletes it first, even with nobody else in it" do
    solo, = create_organization(name: "Just Me").then { |org| [ org, add_member(org, @user, "owner") ] }
    sign_in @user

    delete account_path, params: { password: PASSWORD }
    assert_redirected_to account_path
    assert_match "You're the only owner of Just Me", flash[:alert]
    assert_not @user.reload.anonymized?

    solo.update!(deletion_scheduled_at: 14.days.from_now)
    delete account_path, params: { password: PASSWORD }
    assert_redirected_to root_path
    assert @user.reload.anonymized?
  end

  test "an organization with another owner doesn't block it" do
    assert_equal [], @user.sole_owner_organizations
    @partner.memberships.destroy_all
    assert_equal [ @org ], @user.sole_owner_organizations
  end

  test "a signed-out device is forgotten after 30 days; signed-in ones stay" do
    signed_in = UserSession.start!(@user)
    recent = UserSession.start!(@user).tap { |s| s.update!(revoked_at: 29.days.ago) }
    old = UserSession.start!(@user).tap { |s| s.update!(revoked_at: 31.days.ago) }

    UserSessionCleanupJob.perform_now
    assert UserSession.exists?(signed_in.id)
    assert UserSession.exists?(recent.id)
    assert_not UserSession.exists?(old.id)
  end
end
