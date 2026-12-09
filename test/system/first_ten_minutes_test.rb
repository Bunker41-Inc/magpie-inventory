require "application_system_test_case"

# The first ten minutes in a browser: signing up and setting up, the first scan on a phone, the setup checklist,
# crew with nothing to count, and inviting a few people at once on a phone.
class FirstTenMinutesSystemTest < ApplicationSystemTestCase
  teardown do
    page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: "") rescue nil
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false) rescue nil
    page.execute_script("localStorage.clear()") rescue nil
    reset_viewport
  end

  test "sign up in plain words, set up with example places that fit and a currency from the device's zone, then skip a setup step" do
    page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: "America/Toronto")
    visit new_user_registration_path
    fill_in "Your name", with: "Ana Rivera"
    fill_in "Work email", with: "ana-#{SecureRandom.hex(3)}@example.com"
    fill_in "Password", with: "a long enough password"
    fill_in "Confirm password", with: "a long enough passwrod"
    click_on "Create account"
    assert_text "The passwords don't match. Type the same password in both boxes."
    within("header") { assert_no_link "Create account" } # the form's right here

    fill_in "Password", with: "a long enough password"
    fill_in "Confirm password", with: "a long enough password"
    click_on "Create account"
    assert_text "Set up your organization"
    assert_text "it can't be changed later"
    assert_equal "CAD", find_field("Currency", visible: :all).value, "America/Toronto: Canadian dollars"
    assert find_field("organization[starter]", visible: :all).checked?, "example places on unless turned off"

    fill_in "Organization name", with: "Bean There"
    find("label", text: "Café or coffee shop").click
    assert_text "Bean There › Back room, Fridge, Freezer and Front counter, with categories to match. Without them, you start with one place: Bean There."
    find("label", text: "Plumbing, HVAC & electrical").click
    assert_text "Bean There › Shelves, plus Van 1 and Van 2"
    click_on "Create organization"

    assert_text "Bean There is ready"
    org = Organization.find_by!(name: "Bean There")
    assert_equal "CAD", org.currency
    assert_equal "Bean There", org.main_location.name
    within("#setup-steps") do
      assert_selector ".line-through", text: "Add your places" # the examples count
      assert_link "Or import a list"
      find("button[aria-label='Skip: Print labels']").click
      assert_no_text "Print labels"
    end
    assert_equal [ "labels" ], org.reload.settings["setup_skipped"]
  end

  test "the first scan on a phone: where to count comes first, and a new code in an all-places count asks where it was" do
    user = create_user
    org = Organizations::Setup.call(user:, name: "Rivera Plumbing", use_case: "trades")
    sign_in_as user
    viewport(390, 844)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)

    visit in_org(org, "/")
    click_on "Start counting"
    assert_text "Start scanning"
    picker = find_field("Counting at")
    assert_equal "", picker.value, "all locations"
    start = find("[data-role='done-title']", text: "Start scanning")
    assert_operator picker.rect.y, :<, start.rect.y, "where to count is above the empty counter"
    within("[data-count-session-target='tally']") do
      assert_button "Scan the first item"
      assert_no_button "Done counting" # it's in the header already
    end

    page.execute_script("document.activeElement.blur()")
    page.execute_script(<<~JS)
      for (const ch of "NEW-100") document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    JS
    count = org.stock_counts.sole
    Timeout.timeout(5) { sleep 0.05 until count.unknown_scans.any? }
    assert_no_text "Choose where you're counting first"
    assert_nil count.unknown_scans.sole.location
    within("#found-codes") do
      assert_text "NEW-100", wait: 5
      find("input[aria-label='Name for NEW-100']").fill_in(with: "Pipe tape")
      select "Rivera Plumbing › Shelves", from: "location_id"
      click_on "Add item"
    end
    assert_text "Added Pipe tape and counted 1"
    assert_equal "Rivera Plumbing › Shelves", count.lines.sole.location.path_name
  end

  test "crew with nothing to count are told so, with their other jobs to hand" do
    org, = setup_org(use_case: "cafe")
    staff = create_user
    add_member(org, staff, "crew")
    sign_in_as staff
    visit in_org(org, "/")
    within("nav[aria-label='Everyday jobs']") do
      assert_text "Nothing to count right now"
      click_on "Count"
    end
    assert_selector "h2", text: "Nothing to count right now"
    assert_text "A manager starts counts."
    assert_no_text "Start with one shelf"
    assert_link "Back to Home"
    assert_link org.preset.write_off_profile[:label]
  end

  test "invite several people at once on a phone, with the chosen role in view" do
    org, user, = setup_org(use_case: "cafe")
    sign_in_as user
    viewport(390, 844)
    visit in_org(org, "/settings/invitations/new")
    crew = org.default_invite_role
    chosen = find("label.role-choice", text: crew.name)
    assert chosen.find("input[type=radio]", visible: :all).checked?
    # Its name and what it's for, above the tab bar (the bottom 80px), without scrolling.
    assert_operator chosen.rect.y + 60, :<=, 844 - 80, "the chosen role is on the screen"
    assert_text crew.description # what it can do
    other = all("label.role-choice").find { |label| !label.find("input[type=radio]", visible: :all).checked? }
    assert_no_selector "label.role-choice:not(:has(:checked)) .role-detail", visible: true

    fill_in "Email addresses", with: "ana@example.com, bo@example.com\ncy@example.com"
    click_on "Send invitation"
    assert_text "3 invitations sent"
    assert_equal [ crew.id ], org.invitations.distinct.pluck(:role_id)
    assert other, "there are other roles to choose from"
  end
end
