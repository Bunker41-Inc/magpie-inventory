require "application_system_test_case"

# The parts of the simulated usability test's fixes that live in the browser (ADR-032).
class UsabilityTestFixesSystemTest < ApplicationSystemTestCase
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    stock!(@item, @shelf, 10, actor: @owner)
    sign_in_as @user
  end

  test "a number typed just before Done counting is sent first, and the warning knows it's counted" do
    visit in_org(@org, "/counts/new")
    find("label", text: "A location").click
    check "Shelf"
    click_on "Start counting"
    assert_text "Counting started"
    assert_selector "a[data-count-tab=todo]", text: "To count (1)"

    find("input[aria-label^='Counted quantity of Gloves']").fill_in(with: "5") # no Enter, no tapping elsewhere
    message = accept_confirm(wait: 10) { click_on "Done counting" } # sends anything waiting first, then asks
    assert_equal "Finish counting? Next you'll check any differences before stock changes.", message
    assert_text "Counting finished"
    assert_equal 5, @org.stock_counts.last.lines.sole.counted_quantity
  end

  test "Done counting waits for a number still being saved on a slow device" do
    visit in_org(@org, "/counts/new")
    find("label", text: "A location").click
    check "Shelf"
    click_on "Start counting"
    assert_text "Counting started"
    page.execute_script(<<~JS) # saving to the device's outbox takes a moment, as on a busy phone
      const outbox = window.Stimulus.getControllerForElementAndIdentifier(document.querySelector("[data-controller~='count-session']"), "count-session").outbox
      const put = outbox.put.bind(outbox)
      outbox.put = (op) => new Promise(resolve => setTimeout(resolve, 600)).then(() => put(op))
    JS

    find("input[aria-label^='Counted quantity of Gloves']").fill_in(with: "5")
    message = accept_confirm(wait: 10) { click_on "Done counting" }
    assert_equal "Finish counting? Next you'll check any differences before stock changes.", message
    assert_text "Counting finished"
    assert_equal 5, @org.stock_counts.last.lines.sole.counted_quantity
  end

  test "the tabs follow the count as lines are counted" do
    visit in_org(@org, "/counts/new")
    find("label", text: "A location").click
    check "Shelf"
    click_on "Start counting"
    find("input[aria-label^='Counted quantity of Gloves']").fill_in(with: "3")
    assert_selector "a[data-count-tab=todo]", text: "To count (0)", wait: 5
    assert_selector "a[data-count-tab=counted]", text: "Counted (1)"
  end

  test "a place's type follows its name until one is chosen" do
    visit in_org(@org, "/locations/new")
    fill_in "Name", with: "Van 2"
    assert_equal "vehicle", find("#location_kind", visible: :all).value
    fill_in "Name", with: "Walk-in cooler"
    assert_equal "room", find("#location_kind", visible: :all).value
    click_on "Add location"
    assert_text "Walk-in cooler added"
    assert_equal "room", @org.locations.find_by!(name: "Walk-in cooler").kind
  end

  test "/ goes to search even from a ticked checkbox" do
    visit in_org(@org, "/items")
    box = find("input[type=checkbox][aria-label^='Select Gloves']", match: :first)
    box.click
    box.send_keys("/")
    assert page.evaluate_script("document.activeElement.matches('input[type=search]')"), "focus moved to search"
  end
end
