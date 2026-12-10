require "test_helper"

# The public demo site (ADR-035): with DEMO_SITE=1, one-tap sign-in to shared
# example logins, everything that could lock others out, reach real people
# or spend money turned off, and a nightly wipe and rebuild.
class DemoSiteTest < ActionDispatch::IntegrationTest
  setup do
    ENV["DEMO_SITE"] = "1"
    @owner = create_user(name: "Café Owner", email: "cafe.owner@example.com")
    @cafe = create_organization(name: "Corner Café", owner: @owner, use_case: "cafe")
  end

  teardown { ENV.delete("DEMO_SITE") }

  def org = { script_name: "/o/#{@cafe.slug}" }

  test "the sign-in page offers every example business, one tap per login, and says the logins are shared" do
    get new_user_session_path
    assert_select "h1", /Try .* as your kind of business/
    Demo::BUSINESSES.each { |business| assert_select ".card", text: /#{Regexp.escape(business.name)}/ }
    assert_select "form[action=?] button", demo_sign_in_path(business: "kestrel", login: "mechanic"), text: "As mechanic"
    assert_select "aside[aria-label='About this demo']", text: /Everyone trying it shares these logins/
    assert_select "a", text: "Forgot password?", count: 0
    assert_select "a", text: "Create an account", count: 0
  end

  test "one tap signs in as that login and opens that business" do
    post demo_sign_in_path(business: "cafe", login: "owner")
    assert_redirected_to "/o/#{@cafe.slug}/"
    follow_redirect!
    assert_select "#flash", text: /You're the owner at Corner Café\./
    assert_equal @cafe.id, @owner.reload.last_organization_id
  end

  test "nothing else can be signed into, and a login whose business isn't there yet says so" do
    post demo_sign_in_path(business: "cafe", login: "admin")
    assert_redirected_to new_user_session_path
    post demo_sign_in_path(business: "plumbing", login: "owner")
    assert_redirected_to new_user_session_path
    follow_redirect!
    assert_match "being rebuilt", response.body
    get dashboard_path(org)
    assert_equal "/users/sign_in", URI(response.location).path, "still signed out"
  end

  test "actions that could lock others out, reach real people or spend money are turned off" do
    sign_in @owner
    member = add_member(@cafe, create_user, "member")
    refused = [
      -> { post settings_invitations_path(org), params: { invitation: { email: "someone@real.example", role_id: @cafe.role_for(:member).id } } },
      -> { post settings_invite_links_path(org), params: { invitation: { role_id: @cafe.role_for(:member).id } } },
      -> { patch password_account_path, params: { user: { current_password: "correct horse battery", password: "new password 456", password_confirmation: "new password 456" } } },
      -> { patch account_path, params: { user: { name: "Someone else" } } },
      -> { patch settings_member_path(member, **org), params: { membership: { role_id: @cafe.role_for(:owner).id } } },
      -> { post settings_developer_tokens_path(org), params: { name: "Mine" } },
      -> { post checkout_settings_billing_path(org) },
      -> { post settings_schedule_deletion_path(org) }
    ]
    refused.each do |request|
      request.call
      assert_response :see_other
      follow_redirect!
      assert_match "turned off on the demo site", response.body
    end
    assert_empty @cafe.invitations
    assert_empty @cafe.invite_links
    assert @owner.reload.valid_password?("correct horse battery")
    assert_equal "Café Owner", @owner.name
    assert_equal "member", member.reload.role.key
    assert_nil @cafe.reload.deletion_scheduled_at
  end

  test "signing up and resetting a password are turned off, and the home page opens the picker" do
    get root_path
    assert_redirected_to new_user_session_path
    get new_user_registration_path
    assert_redirected_to new_user_session_path
    post user_password_path, params: { user: { email: "cafe.owner@example.com" } }
    assert_redirected_to new_user_session_path
  end

  test "the everyday work still works, with the banner on every page" do
    sign_in @owner
    get dashboard_path(org)
    assert_response :success
    assert_select "aside[aria-label='About this demo']", text: /Demo site/
    manager = @cafe.role_for(:manager)
    patch settings_role_path(manager, **org), params: { role: { crew_screens: "1" } }
    assert manager.reload.crew_screens?, "trying the settings is part of the demo"
  end

  test "the nightly reset wipes everything and builds the example businesses and Kestrel Steel, with no support login" do
    Demo::Reset.call(kestrel_items: 600, out: StringIO.new)
    assert_equal [ "Demo Hardware Co", "Corner Café", "Northside Plumbing", "Bloom Salon & Spa", "Thread & Co", "Harbour Supply Co.", "Ridgeline Builders",
                   "Eastside Auto & Body", "Maple & Main Gifts", "Summit Office", "Juniper Candle Co.", "Kestrel Steel" ], Organization.order(:id).pluck(:name)
    assert_not User.exists?(email: "support@example.com")
    Demo::BUSINESSES.flat_map(&:logins).each { |login| assert User.find_by!(email: login.email).valid_password?(Demo::PASSWORD), login.email }
    assert_equal "Technician", Organization.find_by!(name: "Northside Plumbing").role_for(:crew).name
  end

  test "the reset and its job do nothing without DEMO_SITE" do
    ENV.delete("DEMO_SITE")
    assert_raises(Demo::Reset::Error) { Demo::Reset.call(kestrel_items: 0) }
    DemoResetJob.perform_now
    assert Organization.exists?(@cafe.id)
    post "/demo/sign_in/cafe/owner"
    assert_response :not_found
  end
end
