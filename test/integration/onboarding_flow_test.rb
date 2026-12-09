require "test_helper"

class OnboardingFlowTest < ActionDispatch::IntegrationTest
  test "a new person signs up, creates an organization and lands on its dashboard" do
    get new_user_registration_path
    assert_response :success

    post user_registration_path, params: { user: { name: "Ana Rivera", email: "ana@example.com", password: "a long enough password", password_confirmation: "a long enough password", time_zone: "America/Chicago" } }
    assert_redirected_to new_organization_path
    user = User.find_by!(email: "ana@example.com")
    assert_nil user.time_zone, "a device's zone isn't a choice: she sees her organization's clock"
    assert_enqueued_emails 1 # confirmation

    follow_redirect!
    assert_response :success
    assert_select "form[data-controller~=timezone] input[type=hidden][name=time_zone][data-timezone-target=field]", count: 2 # set up, and the sample

    post organizations_path, params: { organization: { name: "Rivera Plumbing", use_case: "tools_equipment", starter: "1", currency: "USD" }, time_zone: "America/Chicago" }
    org = Organization.find_by!(name: "Rivera Plumbing")
    assert_equal "America/Chicago", org.time_zone, "the organization starts on the device's clock"
    assert_redirected_to "/o/#{org.slug}/?welcome=1"
    assert user.membership_for(org).owner?
    assert org.locations.exists?(name: "Truck 1")
    assert_equal %w[serials], org.features, "counting-first: other modules are off until someone turns them on"
    assert_not org.feature?("checkouts")
    assert_equal %w[Each Foot Kilogram Liter Meter Pound], org.units.ordered.pluck(:name), "no Box: a box is a pack on the item"

    follow_redirect!
    assert_response :success
    assert_select "h1", /Good (morning|afternoon|evening), Ana/
    assert_select "#first-count", text: /Start by counting what you have/
    assert_select "form[action=?] button", "/o/#{org.slug}/counts", text: /Start counting/
    assert_select "nav[aria-label='Primary'] a.nav-item", minimum: 2 do |links|
      assert_match "Counts", links[1].text, "Counts comes right after Home"
    end

    # One tap starts a count of everything, even before any items exist.
    post "/o/#{org.slug}/counts", params: { stock_count: { scope_kind: "everything", start_now: "1" } }
    count = org.stock_counts.sole
    assert_redirected_to "/o/#{org.slug}/counts/#{count.id}"
    assert count.in_progress?
    follow_redirect!
    assert_select "h3, h2, p", text: /Start scanning/
    # Links inside the org recall the :org path segment.
    assert_select "a[href=?]", "/o/#{org.slug}/items"
  end

  test "signed-in visitors to the root go to their last organization" do
    org, user, = setup_org
    user.update!(last_organization: org)
    sign_in user
    get root_path
    assert_redirected_to "/o/#{org.slug}/"
  end

  test "people without an organization are sent to create one" do
    sign_in create_user
    get root_path
    assert_redirected_to new_organization_path
  end

  test "sample workspace is created separately and labelled as sample data" do
    user = create_user
    sign_in user
    post organizations_path, params: { sample: "1", time_zone: "America/Denver" }
    org = user.organizations.find_by!(demo: true)
    assert_equal "America/Denver", org.time_zone
    assert org.items.count >= 10
    assert Inventory::Verifier.new(org).run.ok?
    follow_redirect!
    assert_select "div", /sample workspace/i
  end

  test "sign-in is rate limited" do
    user = create_user
    11.times { post user_session_path, params: { user: { email: user.email, password: "wrong password!!" } } }
    assert_redirected_to new_user_session_path
    follow_redirect!
    assert_match(/Too many attempts/, flash[:alert].to_s)
  end
end

class TimeZoneTest < ActiveSupport::TestCase
  test "organizations accept any IANA time zone the browser reports" do
    user = create_user
    user.update!(time_zone: "America/Toronto")
    org = Organizations::Setup.call(user:, name: "Toronto Co")
    assert_equal "America/Toronto", org.time_zone
    user.update_columns(time_zone: "Not/AZone")
    assert_equal "UTC", Organizations::Setup.call(user:, name: "Fallback Co").time_zone
  end
end

class NewOrganizationTimeZoneTest < ActionDispatch::IntegrationTest
  test "a new organization starts on the zone picked in Your account, else the device's, else UTC" do
    user = create_user
    sign_in user
    post organizations_path, params: { organization: { name: "Device Co", use_case: "small_business" }, time_zone: "Europe/Lisbon" }
    assert_equal "Europe/Lisbon", Organization.find_by!(name: "Device Co").time_zone

    post organizations_path, params: { organization: { name: "Junk Co", use_case: "small_business" }, time_zone: { "x" => "1" } }
    assert_equal "UTC", Organization.find_by!(name: "Junk Co").time_zone

    user.update!(time_zone: "Tokyo")
    post organizations_path, params: { organization: { name: "Chosen Co", use_case: "small_business" }, time_zone: "Europe/Lisbon" }
    assert_equal "Tokyo", Organization.find_by!(name: "Chosen Co").time_zone
  end
end
