require "test_helper"

class AuthorizationTest < ActionDispatch::IntegrationTest
  setup do
    @org, _, @owner = setup_org
    @loc = create_location(@org, name: "Main")
    @other_loc = create_location(@org, name: "Other")
    @item = create_item(@org)
    stock!(@item, @loc, 5, actor: @owner)
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "viewers can look but not change" do
    user = create_user
    add_member(@org, user, "viewer")
    sign_in user
    get items_path(org)
    assert_response :success
    get new_item_path(org)
    assert_response :forbidden
    post items_path(org), params: { idempotency_key: "v", item: { name: "Nope" } }
    assert_redirected_to "/o/#{@org.slug}/"
    post adjustments_path(org.merge(item_id: @item.id)), params: { idempotency_key: "v2", location_id: @loc.id, adjustment: { change: "add", quantity: "1", reason: "receipt" } }
    assert_equal 5, level(@item, @loc)
    get settings_members_path(org)
    assert_response :forbidden
  end

  test "members cannot open settings or escalate themselves" do
    user = create_user
    membership = add_member(@org, user, "member")
    sign_in user
    get settings_organization_path(org)
    assert_response :forbidden
    patch settings_member_path(membership, **org), params: { membership: { role_id: @org.role_for(:owner).id } }
    assert_equal "member", membership.reload.role.key
  end

  test "admins cannot grant the owner role" do
    user = create_user
    add_member(@org, user, "admin")
    target = add_member(@org, nil, "member")
    sign_in user
    patch settings_member_path(target, **org), params: { membership: { role_id: @org.role_for(:owner).id } }
    assert_equal "member", target.reload.role.key
  end

  test "custom roles cannot include permissions the creator lacks" do
    manager = create_user
    add_member(@org, manager, "admin")
    sign_in manager
    post settings_roles_path(org), params: { role: { name: "Sneaky", permissions: %w[billing.manage] } }
    assert_not @org.roles.exists?(name: "Sneaky")
  end

  test "location-restricted members only see and change their locations" do
    user = create_user
    add_member(@org, user, "member", locations: [ @other_loc ])
    sign_in user
    get location_path(@loc, **org)
    assert_response :not_found
    post adjustments_path(org.merge(item_id: @item.id)), params: { idempotency_key: "r", location_id: @loc.id, adjustment: { change: "remove", quantity: "1", reason: "usage" } }
    assert_equal 5, level(@item, @loc)
    post adjustments_path(org.merge(item_id: @item.id)), params: { idempotency_key: "r2", location_id: @other_loc.id, adjustment: { change: "add", quantity: "2", reason: "receipt" } }
    assert_equal 2, level(@item, @other_loc)
  end

  test "suspended members lose access" do
    user = create_user
    membership = add_member(@org, user, "member")
    membership.update!(status: "suspended")
    sign_in user
    get dashboard_path(org)
    assert_response :not_found
  end
end
