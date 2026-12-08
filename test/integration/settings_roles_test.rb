require "test_helper"

# Settings › Roles (ADR-067): the built-in roles up front; making your own,
# with every permission to tick, under Advanced, closed until there are some.
class SettingsRolesTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org(use_case: "cafe")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }
  def built_in = css_select("#built-in-roles .row .font-medium").map { |name| name.children.first.text.strip }

  test "the built-in roles come first, and your own roles are under Advanced, closed until there are some" do
    get settings_roles_path(org)
    assert_equal %w[Owner Admin Manager Member Crew Viewer], built_in
    assert_select "details#your-own-roles:not([open]) summary", text: /\AAdvanced: your own roles\z/
    assert_select "#your-own-roles a[href=?]", new_settings_role_path(org), text: /Add role/
    assert_select "a[href=?]", new_settings_role_path(org), count: 1, message: "Add role is only under Advanced"

    get new_settings_role_path(org)
    assert_select "input[type=checkbox][name='role[permissions][]']", Permissions::KEYS.size
    post settings_roles_path(org), params: { role: { name: "Shift lead", permissions: %w[counts.perform counts.approve] } }
    assert_redirected_to settings_roles_path(org)

    get settings_roles_path(org)
    assert_select "details#your-own-roles[open] summary", text: /\AAdvanced: your own roles \(1\)\z/
    shift_lead = @org.roles.find_by!(name: "Shift lead")
    assert_select "#your-own-roles .row", text: /Shift lead/ do
      assert_select "a[href=?]", edit_settings_role_path(shift_lead, **org), text: "Edit"
    end
    assert_equal %w[Owner Admin Manager Member Crew Viewer], built_in
  end

  test "a built-in role shows what it allows and its crew screens switch, without choosing buttons" do
    get edit_settings_role_path(@org.role_for(:crew), **org)
    assert_select "li", text: /Count items/
    assert_select "input[type=checkbox][name='role[crew_screens]'][checked]"
    assert_select "input[name*=crew_jobs]", count: 0
    patch settings_role_path(@org.role_for(:crew), **org), params: { role: { crew_screens: "0", crew_jobs: %w[find] } }
    assert_redirected_to settings_roles_path(org)
    assert_not @org.role_for(:crew).reload.crew_screens?
  end

  test "inviting someone offers the roles in plain words, not every permission" do
    @org.roles.create!(name: "Night shift", permissions: %w[stock.adjust])
    get new_settings_invitation_path(org)
    assert_equal [ "Owner", "Admin", "Manager", "Member", "Crew", "Viewer", "Night shift" ],
                 css_select("input[type=radio][name='invitation[role_id]'] + span > span:first-child").map(&:text)
    assert_select "input[type=checkbox][name*=permissions]", count: 0
    assert_select "p.hint", text: /Make your own there, under Advanced\./
  end
end
