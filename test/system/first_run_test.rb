require "application_system_test_case"

# Scenario A: a new person signs up, creates an organization, adds a location
# and an item, and sees it on the dashboard. The dashboard leads with a first
# count (see counting_test.rb for counting before any items exist); adding
# items by hand still works.
class FirstRunTest < ApplicationSystemTestCase
  test "scenario A: sign up to first item on the dashboard" do
    visit new_user_registration_path
    fill_in "Your name", with: "Ana Rivera"
    fill_in "Work email", with: "ana-#{SecureRandom.hex(3)}@example.com"
    fill_in "Password", with: "a long enough password"
    fill_in "Confirm password", with: "a long enough password"
    click_on "Create account"

    assert_text "Set up your organization"
    fill_in "Organization name", with: "Rivera Plumbing"
    find("label", text: "Tools & equipment").click
    uncheck "organization[starter]"
    click_on "Create organization"
    assert_text "Rivera Plumbing is ready"
    assert_text "Start by counting what you have"
    # The organization starts on the browser's clock; the person keeps the organization's.
    org = Organization.find_by!(name: "Rivera Plumbing")
    assert_equal evaluate_script("Intl.DateTimeFormat().resolvedOptions().timeZone"), org.time_zone
    assert_nil org.users.sole.time_zone

    click_on "Locations", match: :first
    click_on "Add location", match: :first
    fill_in "Name", with: "Van 1"
    pick "Vehicle", from: "Type"
    click_on "Add location"
    assert_text "Van 1 added"

    visit current_path.sub(%r{/locations/.*}, "/items/new")
    fill_in "Name", with: "Pipe wrench"
    fill_in "initial_quantity", with: "3"
    click_on "Add item"
    assert_text "Pipe wrench added"
    assert_text "Van 1"

    click_on "Home", match: :first
    # The setup steps tick off (Dashboard::SetupSteps); the change itself is on Activity (ADR-060).
    within("#setup-steps") do
      assert_selector ".line-through", text: "Add your places"
      assert_selector ".line-through", text: "Add your items"
    end
    assert_text "Start by counting what you have" # still no count yet
  end
end
