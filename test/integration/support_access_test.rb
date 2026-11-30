require "test_helper"

# Support access with the owner's consent (ADR-029).
class SupportAccessTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @org, @owner_user, @owner = setup_org
    @co_owner = add_member(@org, nil, "owner")
    @staff = create_user(name: "Sam Support")
    @staff.update!(staff: true, otp_secret: "JBSWY3DPEHPK3PXP", otp_enabled_at: Time.current)
    @item = create_item(@org, name: "Gloves")
  end

  def org = { script_name: "/o/#{@org.slug}" }
  def top = { script_name: "" }

  def grant(access: "view", days: "3")
    sign_in @owner_user
    post settings_support_access_path(org), params: { access:, days:, note: "Our import lost the bins" }
    SupportGrant.current_for(@org)
  end

  def open_session(reason: "Checking the bin import")
    sign_in @staff
    post start_support_session_path(top), params: { organization_id: @org.id, reason: }
  end

  test "an owner grants view-only access; staff open it with a reason, the owners are told, and nothing can change" do
    sign_in @staff
    get dashboard_path(org)
    assert_response :not_found, "no grant, no way in"

    grant
    assert_redirected_to settings_support_access_path(org)
    follow_redirect!
    assert_select "#support-on", text: /Support can open/
    assert_equal "support.access_granted", @org.audit_events.order(:id).last.action

    sign_in @staff
    get dashboard_path(org)
    assert_response :not_found, "a grant alone isn't a session"
    get support_sessions_path(top)
    assert_select "h2", text: @org.name
    assert_select "p", text: /Our import lost the bins/

    assert_enqueued_emails(2) { open_session }
    assert_redirected_to "/o/#{@org.slug}/"
    session_record = SupportSession.sole
    assert_equal [ @staff, "Checking the bin import" ], [ session_record.user, session_record.reason ]
    assert_equal 2, Notification.where(kind: "support_access", user: [ @owner_user, @co_owner.user ]).count
    assert_equal({ "reason" => "Checking the bin import", "access" => "view" }, @org.audit_events.find_by!(action: "support.session_started").data)
    assert_not @staff.memberships.exists?, "no membership is stored"

    get items_path(org)
    assert_response :success
    assert_select "[aria-label='Support session']", text: /as Magpie support · view only/
    get item_path(@item, org)
    assert_response :success
    post items_path(org), params: { idempotency_key: SecureRandom.uuid, item: { name: "Made by support" } }
    assert_equal "You don't have permission to do that", flash[:alert]
    assert_not @org.items.exists?(name: "Made by support")
    get settings_members_path(org)
    assert_response :forbidden
    get settings_support_access_path(org)
    assert_response :forbidden, "support can't change its own access"
    patch notification_settings_path(org), params: { email_frequency: "daily" }
    assert_match "Support sessions don't get notifications", flash[:alert]

    delete end_support_session_path(session_record, top)
    assert_redirected_to support_sessions_path(top)
    assert session_record.reload.ended_at
    get items_path(org)
    assert_response :not_found
  end

  test "with change access, what support does is recorded under their name and the session; the owner can end it at once" do
    grant(access: "full")
    open_session(reason: "Fixing the vendor on gloves")
    post items_path(org), params: { idempotency_key: SecureRandom.uuid, item: { name: "Made by support" } }
    made = @org.items.find_by!(name: "Made by support")
    assert_equal @staff, made.created_by
    event = @org.audit_events.where(auditable: made).sole
    assert_equal [ @staff.id, SupportSession.sole.id ], [ event.user_id, event.data["support_session_id"] ]
    %w[settings_members_path settings_billing_path settings_developers_path].each do |path|
      get public_send(path, org)
      assert_response :forbidden, path
    end

    sign_in @owner_user
    get settings_support_access_path(org)
    assert_select "li", text: /Sam Support.*in now/m
    delete settings_support_access_path(org)
    assert SupportSession.sole.ended_at, "revoking ends the open session"
    assert_equal "support.access_revoked", @org.audit_events.order(:id).last.action
    sign_in @staff
    get items_path(org)
    assert_response :not_found
  end

  test "access ends on its own, needs staff with two-factor, and only owners grant it" do
    grant(days: "1")
    open_session
    get items_path(org)
    assert_response :success
    SupportGrant.update_all(expires_at: 1.minute.ago)
    get items_path(org)
    assert_response :not_found, "expired"

    @staff.update!(otp_enabled_at: nil)
    SupportSession.update_all(ended_at: Time.current)
    open_session
    assert_match "two-factor", flash[:alert]
    get support_sessions_path(top)
    assert_select "[role=alert]", text: /Turn on two-factor/

    regular = create_user
    sign_in regular
    get support_sessions_path(top)
    assert_response :not_found
    post start_support_session_path(top), params: { organization_id: @org.id, reason: "x" }
    assert_response :not_found

    admin = add_member(@org, nil, "admin")
    sign_in admin.user
    get settings_support_access_path(org)
    assert_response :forbidden
    sign_in @owner_user
    post settings_support_access_path(org), params: { access: "view", days: "30" }
    assert_equal "Choose how long", flash[:alert]
    post settings_support_access_path(org), params: { access: "everything", days: "1" }
    assert_match "Access is not included", flash[:alert]
  end
end
