require "test_helper"

# The shared demo account on the real site (ADR-046): demo@example.com / demo123, shown on the sign-in page for
# anyone who wants a look and given to the app stores' reviewers. Nothing that could lock others out, reach real
# people, spend money or put an upload in front of everyone; no IP addresses kept; a cap on each visitor's changes;
# and its organization rebuilt every night.
class DemoAccountTest < ActionDispatch::IntegrationTest
  setup do
    ENV["DEMO_ACCOUNT"] = "1"
    @org = Demo::Account.reset!
    @user = Demo::Account.user
  end

  teardown { ENV.delete("DEMO_ACCOUNT") }

  def org = { script_name: "/o/#{@org.slug}" }

  def sign_in_with_password(password = Demo::Account::PASSWORD, env: {})
    post user_session_path, params: { user: { email: Demo::Account::EMAIL, password: } }, env:
  end

  test "the sign-in page offers it, and its short password opens the example business" do
    get new_user_session_path
    assert_select "section[aria-labelledby=demo-account-heading]", text: /demo@example\.com.*password.*demo123/m do
      assert_select "input[type=hidden][name='user[email]'][value=?]", "demo@example.com"
      assert_select "input[type=hidden][name='user[password]'][value=?]", "demo123"
      assert_select "input[type=submit][value=?]", "Open the demo account"
    end
    sign_in_with_password
    assert_redirected_to "/o/#{@org.slug}/"
    follow_redirect!
    follow_redirect! while response.redirect?
    assert_select "aside[aria-label='About the demo account']", text: /Everyone trying .* shares it/
  end

  test "it's an owner of a small example business, and the page doesn't offer it without DEMO_ACCOUNT" do
    assert @user.demo?
    assert @user.valid_password?("demo123")
    assert @user.confirmed?
    assert_equal [ "Daybreak Coffee" ], @user.organizations.pluck(:name)
    assert_equal "owner", @user.membership_for(@org).role.key
    assert_equal Demo::Cafe::ITEMS.size, @org.items.count
    assert_equal 2, @org.stock_counts.count, "one finished count and one under way"
    assert @org.items.all? { |item| item.photos.attached? }, "a photo on every item, for the screens and their screenshots"
    assert_not @org.demo?, "not labelled a sample workspace: nobody here has real organizations to keep apart"

    ENV.delete("DEMO_ACCOUNT")
    get new_user_session_path
    assert_select "#demo-account-heading", count: 0
  end

  test "each night's rebuild throws away the day's changes and keeps the address and everyone signed in" do
    sign_in @user
    post items_path(org), params: { idempotency_key: SecureRandom.uuid, item: { name: "Something rude" } }
    @user.update_columns(name: "Changed", time_zone: "Tokyo", preferences: { "theme" => "dark" }, failed_attempts: 7)
    password_hash = @user.reload.encrypted_password

    rebuilt = Demo::Account.reset!
    assert_not Organization.exists?(@org.id)
    assert_equal @org.slug, rebuilt.slug, "open pages and the apps carry on at the same address"
    assert_not rebuilt.items.exists?(name: "Something rude")
    assert_equal Demo::Cafe::ITEMS.size, rebuilt.items.count
    @user.reload
    assert_equal [ "Demo User", nil, {}, 0 ], [ @user.name, @user.time_zone, @user.preferences, @user.failed_attempts ]
    assert_equal password_hash, @user.encrypted_password, "a new hash would sign everyone out"
    assert_equal rebuilt.id, @user.last_organization_id
    get dashboard_path(script_name: "/o/#{rebuilt.slug}")
    assert_response :success

    @user.update_column(:encrypted_password, User.new(password: "something else entirely").encrypted_password)
    Demo::Account.reset!
    assert @user.reload.valid_password?("demo123"), "a changed password is put back"
  end

  test "the business it used to be makes way for the café, at the café's own address" do
    @org.update_columns(name: "Demo Hardware Co", slug: "demo-hardware-co")
    rebuilt = Demo::Account.reset!
    assert_not Organization.exists?(@org.id)
    assert_equal [ "Daybreak Coffee", "daybreak-coffee" ], [ rebuilt.name, rebuilt.slug ]
  end

  test "an organization a real person also belongs to is never deleted, and a regular account at that address is never taken over" do
    owner = create_user
    real = create_organization(owner:)
    add_member(real, @user, "member")
    Demo::Account.reset!
    assert Organization.exists?(real.id)
    assert_not real.memberships.exists?(user: @user), "the demo login just leaves it"
    assert real.memberships.exists?(user: owner)

    current = @user.organizations.sole
    @user.update_column(:demo, false)
    assert_raises(Demo::Account::Error) { Demo::Account.reset! }
    assert Organization.exists?(current.id)
  end

  test "the nightly job rebuilds it only with DEMO_ACCOUNT, and never on the demo site" do
    DemoResetJob.perform_now
    assert_not Organization.exists?(@org.id)
    rebuilt = @user.organizations.sole

    ENV.delete("DEMO_ACCOUNT")
    DemoResetJob.perform_now
    assert Organization.exists?(rebuilt.id)

    ENV["DEMO_ACCOUNT"] = "1"
    ENV["DEMO_SITE"] = "1"
    assert_not Demo::Account.enabled?
  ensure
    ENV.delete("DEMO_SITE")
  end

  test "wrong passwords never lock it, though they still lock everyone else" do
    12.times { assert_not @user.reload.valid_for_authentication? { false } }
    assert_not @user.reload.access_locked?
    assert @user.valid_for_authentication? { true }

    someone = create_user
    12.times { someone.reload.valid_for_authentication? { false } }
    assert someone.reload.access_locked?
  end

  test "what could lock others out, reach real people, spend money or show an upload to everyone is refused" do
    sign_in @user
    item = @org.items.first
    photos = item.photos.blobs.pluck(:id)
    refused = [
      -> { patch password_account_path, params: { user: { current_password: "demo123", password: "a brand new password", password_confirmation: "a brand new password" } } },
      -> { patch account_path, params: { user: { name: "Someone else", email: "someone@real.example" } } },
      -> { delete account_path, params: { password: "demo123" } },
      -> { post "/account/two_factor" },
      -> { delete others_devices_path },
      -> { post settings_invitations_path(org), params: { invitation: { email: "someone@real.example", role_id: @org.role_for(:member).id } } },
      -> { post settings_invite_links_path(org), params: { invitation: { role_id: @org.role_for(:member).id } } },
      -> { post settings_developer_tokens_path(org), params: { name: "Mine" } },
      -> { post settings_schedule_deletion_path(org) },
      -> { post checkout_settings_billing_path(org) },
      -> { post settings_support_access_path(org) },
      -> { post item_photos_path(item, **org), params: { kind: "photos", files: [ fixture_file_upload("sortly_export.csv", "text/csv") ] } },
      -> { post imports_path(org), params: { file: fixture_file_upload("sortly_export.csv", "text/csv") } },
      -> { post "/organizations", params: { organization: { name: "Mine now", use_case: "small_business" } } }
    ]
    refused.each_with_index do |request, i|
      request.call
      assert_response :redirect, "request #{i}"
      assert_equal DemoSite::ACCOUNT_MESSAGE, flash[:alert], "request #{i}"
    end
    @user.reload
    assert @user.valid_password?("demo123")
    assert_equal [ "Demo User", "demo@example.com" ], [ @user.name, @user.email ]
    assert_not @user.otp_enabled?
    assert_empty @org.invitations
    assert_empty @org.invite_links
    assert_nil @org.reload.deletion_scheduled_at
    assert_equal [ @org.id ], @user.organizations.pluck(:id)
    assert_equal photos, item.reload.photos.blobs.pluck(:id), "the photo it came with, and no other"
    assert_empty @org.imports
  end

  test "an order can't be emailed from it, so nobody can send mail to a stranger by changing a vendor's address" do
    @org.update!(features: @org.features | %w[purchasing])
    vendor = @org.vendors.create!(name: "Stranger Supply", email: "stranger@real.example")
    po = @org.purchase_orders.create!(vendor:, status: "approved", ship_to_location: @org.locations.first, created_by: @user)
    po.lines.create!(organization: @org, item: @org.items.first, quantity_ordered: 1, unit_cost: 2)
    sign_in @user
    assert_no_enqueued_emails do
      post email_purchase_order_path(po, **org)
    end
    assert_equal DemoSite::ACCOUNT_MESSAGE, flash[:alert]
    assert_equal "approved", po.reload.status
  end

  test "roles can be looked at but not changed, so nobody can name one something rude for everyone to see" do
    sign_in @user
    member = @org.role_for(:member)
    get settings_roles_path(org)
    assert_select "a", text: /Add role/, count: 0
    assert_select "p", text: /Roles can't be changed in the demo account/
    get edit_settings_role_path(member, **org)
    assert_response :success
    [
      -> { get new_settings_role_path(org) },
      -> { post settings_roles_path(org), params: { role: { name: "Something rude", permissions: [ "items.view" ] } } },
      -> { patch settings_role_path(member, **org), params: { role: { crew_screens: "1" } } },
      -> { delete settings_role_path(member, **org) }
    ].each_with_index do |request, i|
      request.call
      assert_response :redirect, "request #{i}"
      assert_equal DemoSite::ACCOUNT_MESSAGE, flash[:alert], "request #{i}"
    end
    assert_not @org.roles.exists?(name: "Something rude")
    assert_not member.reload.crew_screens?
  end

  test "everyday work and settings still work, but the organization's name stays put" do
    sign_in @user
    post items_path(org), params: { idempotency_key: SecureRandom.uuid, item: { name: "Ladder" } }
    assert @org.items.exists?(name: "Ladder")
    patch settings_organization_path(org), params: { organization: { name: "Something rude", currency: "CAD" } }
    assert_equal [ "Daybreak Coffee", "CAD" ], @org.reload.slice(:name, :currency).values
    get settings_organization_path(org)
    assert_select "input[name='organization[name]'][disabled]"
  end

  test "nothing is emailed to it, and anyone else on the same email still gets theirs" do
    post user_password_path, params: { user: { email: "demo@example.com" } }
    perform_enqueued_jobs
    assert_empty ActionMailer::Base.deliveries

    ActionMailer::Base.mail(from: "app@example.org", to: [ "Demo@example.com", "someone@example.org" ], subject: "Hi", body: "Hello").deliver_now
    assert_equal [ [ "someone@example.org" ] ], ActionMailer::Base.deliveries.map(&:to)
  end

  test "the addresses its visitors come from aren't kept" do
    sign_in_with_password(env: { "REMOTE_ADDR" => "203.0.113.9" })
    @user.reload
    assert_nil @user.current_sign_in_ip
    assert_nil @user.last_sign_in_ip
    assert_nil @user.user_sessions.order(:id).last.ip_address
    post items_path(org), params: { idempotency_key: SecureRandom.uuid, item: { name: "Bucket" } }, env: { "REMOTE_ADDR" => "203.0.113.9" }
    event = AuditEvent.where(organization: @org).order(:id).last
    assert_equal "item.created", event.action
    assert_nil event.ip_address
  end

  test "each visitor's changes are capped, without holding up anyone else" do
    sign_in @user
    120.times { patch preferences_account_path, params: { theme: "dark" }, env: { "REMOTE_ADDR" => "203.0.113.9" } }
    patch preferences_account_path, params: { theme: "system" }, env: { "REMOTE_ADDR" => "203.0.113.9" }
    assert_equal DemoSite::FLOOD_MESSAGE, flash[:alert]
    post stock_count_entries_path(@org.stock_counts.first, format: :json, **org), params: { entries: [] }, as: :json, env: { "REMOTE_ADDR" => "203.0.113.9" }
    assert_response :too_many_requests

    assert_equal "dark", @user.reload.theme
    patch preferences_account_path, params: { theme: "light" }, env: { "REMOTE_ADDR" => "198.51.100.4" }
    assert_equal "light", @user.reload.theme, "someone else's change goes through"
    get dashboard_path(org), env: { "REMOTE_ADDR" => "203.0.113.9" }
    assert_response :success, "looking around isn't capped"
  end
end
