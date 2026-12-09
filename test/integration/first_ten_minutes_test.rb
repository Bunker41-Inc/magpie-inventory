require "test_helper"

# The first ten minutes: setting up, the first scan, the setup checklist, crew with nothing to count, signing up
# and inviting people.
class FirstTenMinutesTest < ActionDispatch::IntegrationTest
  def org_path(org) = { script_name: "/o/#{org.slug}" }

  def new_organization(name:, use_case:, starter: "1", currency: "USD", **params)
    post organizations_path, params: { organization: { name:, use_case:, starter:, currency: }, **params }
    Organization.find_by!(name:)
  end

  # ---- setting up -------------------------------------------------------------------

  test "every new organization starts with one place named after it, with the examples inside it unless they're turned off" do
    sign_in create_user
    get new_organization_path
    assert_select "input[type=checkbox][name='organization[starter]'][checked]"

    plumbing = new_organization(name: "Rivera Plumbing", use_case: "trades")
    main = plumbing.main_location
    assert_equal "Rivera Plumbing", main.name
    assert_equal [ "Shelves" ], main.children.reorder(:id).map(&:name)
    assert_equal [ "Van 1", "Van 2" ], plumbing.locations.where(parent_id: nil).where.not(id: main.id).order(:id).map(&:name), "vans beside it"

    kitchen = new_organization(name: "Fennel & Fig", use_case: "food_service")
    assert_equal [ "Kitchen", "Bar" ], kitchen.main_location.children.reorder(:id).map(&:name), "rooms go inside a building named for it"

    plain = new_organization(name: "Plain Goods", use_case: "general", starter: "0")
    assert_equal [ "Plain Goods" ], plain.locations.map(&:name)
    assert_empty plain.categories

    user = create_user
    assert_empty Organizations::Setup.call(user:, name: "Seeded", use_case: "warehouse", starter: false, main_place: false).locations
    sample = Organizations::SampleData.create_for(user)
    assert_equal "Shop", sample.main_location.name, "the sample workspace keeps its shop"
  end

  test "the setup screen says what the examples are for the business type, and that the type can't change" do
    sign_in create_user
    get new_organization_path
    assert_no_match "You can change any of this later", response.body
    assert_no_match "Warehouse › Aisle 1 › Shelf A", response.body
    assert_select "p", text: /it can't be changed later\. The name and currency can\./
    previews = JSON.parse(css_select("form[data-controller~=setup-preview]").first["data-setup-preview-previews-value"])
    assert_equal "%{name} › Back room, Fridge, Freezer and Front counter, with categories to match. Without them, you start with one place: %{name}.", previews["cafe"]
    assert_equal "%{name} › Shelves, plus Van 1 and Van 2, with categories to match. Without them, you start with one place: %{name}.", previews["trades"]
    assert_equal "You start with one place: %{name}.", previews["general"]
  end

  test "the currency comes from where the device is: its time zone, else its language" do
    assert_equal "CAD", Money.currency_for(zone: "America/Toronto", locale: nil)
    assert_equal "USD", Money.currency_for(zone: "America/Chicago", locale: "en-CA")
    assert_equal "GBP", Money.currency_for(zone: "Europe/London", locale: nil)
    assert_equal "INR", Money.currency_for(zone: "Asia/Calcutta", locale: nil)
    assert_equal "CAD", Money.currency_for(zone: "", locale: "fr-CA")
    assert_nil Money.currency_for(zone: "Etc/UTC", locale: "en")

    sign_in create_user
    get new_organization_path, headers: { "Accept-Language" => "en-CA,en;q=0.8" }
    assert_select "select[name='organization[currency]'] option[selected]", text: "CAD"
    assert_select "select[name='organization[currency]'][data-controller=currency-guess]"

    org = new_organization(name: "North Hardware", use_case: "general", currency: "", time_zone: "America/Toronto")
    assert_equal "CAD", org.currency
  end

  # ---- the count screen ---------------------------------------------------------------

  test "a count opens where this person last counted, unless they chose all locations" do
    org, user, membership = setup_org
    front, back = create_location(org, name: "Front"), create_location(org, name: "Back")
    cups, lids = create_item(org, name: "Cups"), create_item(org, name: "Lids")
    stock!(cups, front, 5)
    stock!(lids, back, 5)
    first = Counts::Create.new(organization: org, actor: membership, scope_kind: "everything").tap(&:save).count
    sign_in user

    get stock_count_path(first, **org_path(org))
    assert_select "select#count-location option[selected]", count: 0

    Counts::RecordEntry.call(count: first, actor: membership, client_uuid: SecureRandom.uuid, quantity: 5, mode: "set", line: first.lines.find_by!(item: lids))
    get stock_count_path(first, **org_path(org))
    assert_select "select#count-location option[selected][value=?]", back.id.to_s
    get stock_count_path(first, **org_path(org), location_id: "all")
    assert_select "select#count-location option[selected]", count: 0
    assert_select "input[type=hidden][name=location_id][value=all]"

    # The next count opens at the same shelf.
    second = Counts::Create.new(organization: org, actor: membership, scope_kind: "everything").tap(&:save).count
    get stock_count_path(second, **org_path(org))
    assert_select "select#count-location option[selected][value=?]", back.id.to_s
  end

  test "in an all-locations count, a new code is kept to name and asks where it was" do
    org, user, membership = setup_org
    front, back = create_location(org, name: "Front"), create_location(org, name: "Back")
    stock!(create_item(org, name: "Cups"), front, 5)
    stock!(create_item(org, name: "Lids"), back, 5)
    count = Counts::Create.new(organization: org, actor: membership, scope_kind: "everything").tap(&:save).count
    sign_in user

    post stock_count_entries_path(count, **org_path(org), format: :json), params: { client_uuid: SecureRandom.uuid, code: "NEW-1" }, as: :json
    assert_response :success
    assert_equal "unknown", response.parsed_body["status"]
    assert_match "Say where it was when it's named", response.parsed_body["message"]
    assert_nil count.unknown_scans.sole.location

    get stock_count_found_codes_path(count, **org_path(org))
    assert_select "select[name=location_id] option", text: "Where was it?"
  end

  # ---- Home ---------------------------------------------------------------------------

  test "Home keeps a short setup checklist until each step is done or skipped" do
    user = create_user
    sign_in user
    org = new_organization(name: "Rivera Plumbing", use_case: "general", starter: "0")
    get dashboard_path(org_path(org))
    assert_select "#setup-steps li", count: 4
    assert_select "#setup-steps li", text: /Add your places.*Everything is at Rivera Plumbing for now/m
    assert_select "#setup-steps a[href=?]", new_import_path(org_path(org)), text: "Or import a list"
    assert_select "#setup-steps button[aria-label='Skip: Print labels']"

    van = org.locations.create!(name: "Van 1", kind: "vehicle")
    create_item(org, name: "Pipe wrench")
    get dashboard_path(org_path(org))
    assert_select "#setup-steps .line-through", text: "Add your places"
    assert_select "#setup-steps .line-through", text: "Add your items"

    post skip_setup_step_path("invite", **org_path(org))
    assert_redirected_to dashboard_path(org_path(org))
    get dashboard_path(org_path(org))
    assert_select "#setup-steps li", count: 3
    assert_select "#setup-steps", text: /Invite someone/, count: 0

    post labels_path(org_path(org)), params: { location_ids: [ van.id ], symbology: "qr", template: "thermal_2x1" }
    get dashboard_path(org_path(org))
    assert_select "#setup-steps", count: 0, message: "every step done or skipped"

    # Done stays done, even if the van goes.
    van.archive!
    get dashboard_path(org_path(org))
    assert_select "#setup-steps", count: 0
  end

  test "the checklist only offers what this person can do, and only they can skip it" do
    org, = setup_org
    viewer = create_user
    add_member(org, viewer, "viewer")
    sign_in viewer
    get dashboard_path(org_path(org))
    assert_select "#setup-steps", count: 0
    post skip_setup_step_path("places", **org_path(org))
    assert_empty Array(org.reload.settings["setup_skipped"])
  end

  test "Import stays on Items after the first item" do
    org, user, = setup_org
    create_item(org, name: "Gloves")
    sign_in user
    get items_path(org_path(org))
    assert_select "a[href=?]", new_import_path(org_path(org)), text: /Import/
  end

  # ---- crew ---------------------------------------------------------------------------

  test "crew with nothing to count are told so, not asked to start a count" do
    org, = setup_org(use_case: "cafe")
    shelf = create_location(org, name: "Shelf")
    stock!(create_item(org, name: "Cups"), shelf, 5)
    staff = create_user
    add_member(org, staff, "crew")
    sign_in staff

    get dashboard_path(org_path(org))
    assert_select "nav[aria-label='Everyday jobs'] a", text: /Count.*Nothing to count right now/m
    get stock_counts_path(org_path(org))
    assert_select "h2", "Nothing to count right now"
    assert_match "A manager starts counts", response.body
    assert_no_match "Start with one shelf", response.body
    assert_select "a[href=?]", new_stock_count_path(org_path(org)), count: 0

    owner = org.memberships.joins(:role).find_by!(roles: { key: "owner" })
    Counts::Create.new(organization: org, actor: owner, scope_kind: "everything").tap(&:save)
    get dashboard_path(org_path(org))
    assert_select "nav[aria-label='Everyday jobs'] a", text: /Count.*1 count to do/m
  end

  # ---- signing up and inviting ------------------------------------------------------------

  test "signing up says what's wrong in plain words, and the header doesn't offer the form you're on" do
    get new_user_registration_path
    assert_select "header a", text: "Create account", count: 0
    post user_registration_path, params: { user: { name: "", email: "ana@", password: "short", password_confirmation: "different" } }
    assert_response :unprocessable_content
    assert_select "header a", text: "Create account", count: 0
    within_errors = css_select("#error_explanation li").map(&:text)
    assert_includes within_errors, "Enter your name."
    assert_includes within_errors, "That email address doesn't look right. Check it for typos."
    assert_includes within_errors, "Your password needs at least 12 characters."
    assert_includes within_errors, "The passwords don't match. Type the same password in both boxes."
    assert_no_match "Password confirmation doesn't match Password", response.body

    get new_user_session_path
    assert_select "header a", text: "Create account"
  end

  test "several people can be invited at once, with the same role" do
    org, user, = setup_org
    add_member(org, create_user(email: "dana@example.com"), "member")
    sign_in user
    get new_settings_invitation_path(org_path(org))
    assert_select "textarea[name='invitation[emails]']"
    member = org.role_for(:member).id

    post settings_invitations_path(org_path(org)), params: { invitation: { emails: "ana@example.com, bo.example.com\ndana@example.com", role_id: member } }
    assert_response :unprocessable_content
    assert_match "Nothing was sent yet", response.body
    assert_select "li", text: "bo.example.com doesn't look like an email address."
    assert_select "li", text: "dana@example.com is already in #{org.name}."
    assert_empty org.invitations

    assert_enqueued_emails 3 do
      post settings_invitations_path(org_path(org)), params: { invitation: { emails: "ana@example.com, Bo@Example.com\ncy@example.com\nana@example.com", role_id: member } }
    end
    assert_redirected_to settings_members_path(org_path(org))
    assert_equal "3 invitations sent: ana@example.com, bo@example.com, and cy@example.com.", flash[:notice]
    assert_equal %w[ana@example.com bo@example.com cy@example.com], org.invitations.order(:id).pluck(:email)
    assert_equal [ member ], org.invitations.distinct.pluck(:role_id)
  end
end
