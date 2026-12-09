require "test_helper"

# Invite links (ADR-077): a link to share for a role, with an expiry, a number of uses and a way to turn it off, for
# people who can invite only, never in the shared demo logins; and limiting someone to a site instead of 160 shelves.
class InviteLinksTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @org, @owner, = setup_org(name: "Bean There Café")
    @cafe = create_location(@org, name: "Bean There Café")
    @back = create_location(@org, name: "Back room", parent: @cafe)
    @truck = create_location(@org, name: "Food truck", kind: "vehicle")
    @crew = @org.role_for(:crew)
    sign_in @owner
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def make_link(role: @crew, **params)
    post settings_invite_links_path(org), params: { invitation: { role_id: role.id, emails: "" }, **params }
    @org.invite_links.order(:id).last
  end

  def with_plans(plans)
    original = Plan.method(:all)
    Plan.define_singleton_method(:all) { plans }
    yield
  ensure
    Plan.define_singleton_method(:all, original)
  end

  test "an owner makes a link for Crew at one site, and someone new joins through it with that role and place" do
    get new_settings_invitation_path(org)
    assert_select "h2", text: "Or share an invite link"
    assert_select "button[formaction=?]", settings_invite_links_path(org), text: "Create invite link"

    link = make_link(invitation: { role_id: @crew.id, location_ids: [ @cafe.id ] }, link_days: "1", link_uses: "5")
    assert_redirected_to settings_members_path(anchor: "invite-link-#{link.id}", **org)
    assert_equal [ 5, 0, [ @cafe.id ] ], [ link.max_uses, link.uses_count, link.location_ids ]
    assert_in_delta 1.day.from_now, link.expires_at, 5.seconds
    get settings_members_path(org)
    assert_select "#invite-link-#{link.id}", text: /Join as #{@crew.name} · only Bean There Café/
    url = css_select("#invite-link-#{link.id} input[readonly]").first["value"]
    assert_equal "http://www.example.com/join/#{link.token}", url, "outside the organization's /o/ address, for people who aren't in it yet"

    sign_out @owner
    get URI(url).path
    assert_response :success
    assert_select "h1", text: "Join Bean There Café"
    assert_select "p", text: /shared this link to join as #{@crew.name} at Bean There Café/
    assert_emails 1 do
      post URI(url).path, params: { user: { name: "Sam Brew", email: "sam@example.com", password: "a long enough password", password_confirmation: "a long enough password" } }
    end
    assert_match %r{/o/#{@org.slug}/?\z}, response.location
    sam = User.find_by!(email: "sam@example.com")
    assert_not sam.confirmed?, "the link doesn't prove the address, so it's confirmed as any sign-up is"
    membership = @org.memberships.find_by!(user: sam)
    assert_equal [ @crew, [ @cafe.id ] ], [ membership.role, membership.allowed_location_ids ]
    assert membership.location_permitted?(@back), "a site includes everything inside it"
    assert_not membership.location_permitted?(@truck)
    assert_equal 1, link.reload.uses_count
    assert AuditEvent.exists?(action: "membership.joined", auditable: membership)
  end

  test "someone signed in joins with one click, and an account that exists signs in first" do
    link = make_link
    existing = create_user(email: "dana@example.com")
    sign_in existing
    get join_path(link.token)
    assert_select "p", text: /Signed in as dana@example.com/
    post join_path(link.token)
    assert @org.memberships.exists?(user: existing, role: @crew)
    get join_path(link.token)
    assert_select "p", text: "You're already in Bean There Café."

    sign_out existing
    create_user(email: "eli@example.com")
    post join_path(link.token), params: { user: { name: "Eli", email: "eli@example.com", password: "a long enough password", password_confirmation: "a long enough password" } }
    assert_redirected_to new_user_session_path
    assert_match "Sign in, and you'll come back here", flash[:alert]
  end

  test "an expired, used up or turned off link says so; a made-up one isn't found" do
    link = make_link(link_uses: "1")
    stranger = create_user
    sign_in stranger
    post join_path(link.token)
    get join_path(link.token)
    assert_response :gone
    assert_match "used as many times as it allows", response.body

    sign_in @owner
    other = make_link
    delete settings_invite_link_path(other, **org)
    assert_match "turned off", flash[:notice]
    get join_path(other.token)
    assert_response :gone
    assert_match "This link was turned off.", response.body

    expired = make_link
    expired.update_columns(expires_at: 1.minute.ago)
    get join_path(expired.token)
    assert_match "This link has expired.", response.body
    get settings_members_path(org)
    assert_select "[id^=invite-link-]", count: 0, message: "only links that still work are listed"

    get join_path("not-a-real-link")
    assert_response :not_found
  end

  test "a link respects the plan's seats, never makes an owner, and gives no more access than its maker has" do
    link = make_link
    small = Plan.new(key: "default", name: "Tiny", stripe_price_id: nil, limits: { "members" => 1 }, features: "all", api: true)
    with_plans([ small ]) do
      sign_in create_user
      post join_path(link.token)
      assert_redirected_to join_path(link.token)
      assert_match "no room for more people on its plan", flash[:alert]
      assert_equal 0, link.reload.uses_count
      sign_in @owner
      post settings_invite_links_path(org), params: { invitation: { role_id: @crew.id } }
      assert_match "member limit", flash[:alert]
    end

    make_link(role: @org.role_for(:owner))
    assert_match "can't be Owner", flash[:alert]
    assert_not @org.invite_links.exists?(role: @org.role_for(:owner))

    sign_in add_member(@org, nil, "admin").user
    post settings_invite_links_path(org), params: { invitation: { role_id: @org.role_for(:owner).id } }
    assert_match "more access than you have", flash[:alert]

    sign_in add_member(@org, nil, "member").user
    post settings_invite_links_path(org), params: { invitation: { role_id: @crew.id } }
    assert_response :see_other
    assert_equal 1, @org.invite_links.count, "only the first link"
    get settings_members_path(org)
    assert_response :forbidden
  end

  test "a suspended or removed member can't use a link to get back in" do
    link = make_link
    suspended = add_member(@org, nil, "member").tap { |m| m.update!(status: "suspended") }
    sign_in suspended.user
    post join_path(link.token)
    assert_match "is paused", flash[:alert]
    assert_equal "suspended", suspended.reload.status

    sign_in @owner
    removed = add_member(@org, nil, "member")
    delete settings_member_path(removed, **org)
    assert_equal "#{removed.user.name} was removed.", flash[:notice]
    sign_in removed.user
    assert_no_difference -> { @org.memberships.count } do
      post join_path(link.token)
    end
    assert_match "You were removed from #{@org.name}, so a link can't add you back", flash[:alert]
    assert_equal 0, link.reload.uses_count
  end

  test "invite links are turned off on the demo site and in the shared demo account" do
    link = make_link
    ENV["DEMO_SITE"] = "1"
    post settings_invite_links_path(org), params: { invitation: { role_id: @crew.id } }
    assert_equal DemoSite::MESSAGE, flash[:alert]
    get new_settings_invitation_path(org)
    assert_select "button", text: "Create invite link", count: 0
    assert_select "p", text: /Invite links are turned off in the demo/
    sign_out @owner
    get join_path(link.token)
    assert_equal DemoSite::MESSAGE, flash[:alert]
    ENV.delete("DEMO_SITE")

    ENV["DEMO_ACCOUNT"] = "1"
    demo_org = Demo::Account.reset!
    sign_in Demo::Account.user
    post settings_invite_links_path(script_name: "/o/#{demo_org.slug}"), params: { invitation: { role_id: demo_org.role_for(:crew).id } }
    assert_equal DemoSite::ACCOUNT_MESSAGE, flash[:alert]
    assert_empty demo_org.invite_links
    post join_path(link.token)
    assert_equal DemoSite::ACCOUNT_MESSAGE, flash[:alert]
    assert_not @org.memberships.exists?(user: Demo::Account.user)
  ensure
    ENV.delete("DEMO_SITE")
    ENV.delete("DEMO_ACCOUNT")
  end

  test "limiting someone to places: the sites first, everything inside them behind Choose places" do
    shelves = 12.times.map { |n| create_location(@org, name: "Shelf #{n + 1}", parent: @back) }
    get new_settings_invitation_path(org)
    assert_select "fieldset legend", text: "Sites"
    assert_select "input#inv_loc_#{@cafe.id}"
    assert_select "input#inv_loc_#{@truck.id}"
    assert_select "details summary", text: /Choose places \(13 inside the sites\)/
    assert_select "details details input#inv_loc_#{shelves.last.id}"

    post settings_invitations_path(org), params: { invitation: { emails: "kai@example.com", role_id: @crew.id, location_ids: [ @cafe.id ] } }
    invitation = @org.invitations.find_by!(email: "kai@example.com")
    assert_equal [ @cafe.id ], invitation.location_ids

    member = add_member(@org, nil, "member", locations: [ shelves.first ])
    get edit_settings_member_path(member, **org)
    assert_select "details[open] details[open] input#loc_#{shelves.first.id}[checked]", message: "a chosen shelf shows, open"
  end
end
