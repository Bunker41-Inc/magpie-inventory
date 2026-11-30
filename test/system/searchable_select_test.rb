require "application_system_test_case"

# Dropdowns with more than 10 options become a searchable list
# (searchable_select_controller); the hidden select underneath still carries
# the value, so the forms behind them don't change.
class SearchableSelectTest < ApplicationSystemTestCase
  setup do
    @org, @user, @owner = setup_org
    @from = create_location(@org, name: "Warehouse")
    @bays = 12.times.map { |i| create_location(@org, name: format("Bay %02d", i + 1)) }
    @gloves = create_item(@org, name: "Gloves")
    stock!(@gloves, @from, 10, actor: @owner)
    sign_in_as @user
  end

  # What the field shows (its screen-reader text also names the field).
  def shown(trigger) = trigger.find("span[aria-hidden]").text

  test "a long dropdown is searched and chosen from; a required one says so when left empty" do
    visit in_org(@org, "/transfers/new?item_id=#{@gloves.id}&from_location_id=#{@from.id}")
    to = find("#to_location_id + .select-trigger")
    assert_equal "Choose a location", shown(to)

    click_on "Move"
    assert_text "Choose one from the list."
    assert page.evaluate_script("document.activeElement.matches('#to_location_id + .select-trigger')"), "focus goes to the field"

    to.click
    within(".select-pop:popover-open") do
      assert_selector "[role=option]", count: 13 # the blank and 12 bays (not Warehouse, the source)
      find("input[type=search]").send_keys("bay 07")
      assert_selector "[role=option]", count: 1
      assert_selector "[role=option][aria-selected=true]", text: "Bay 07"
      find("input[type=search]").send_keys(:enter)
    end
    assert_no_selector ".select-pop:popover-open"
    assert_equal "Bay 07", shown(to)
    assert_no_text "Choose one from the list."

    click_on "Move"
    assert_text "Moved"
    assert_equal 1, level(@gloves, @bays[6])
  end

  test "works from the keyboard, and shows a value set by other code" do
    visit in_org(@org, "/transfers/new?item_id=#{@gloves.id}&from_location_id=#{@from.id}")
    to = find("#to_location_id + .select-trigger")
    to.send_keys("1") # typing on the closed field starts a search
    within(".select-pop:popover-open") do
      assert_selector :field, type: "search", with: "1"
      assert_selector "[role=option]", count: 4 # Bay 01, 10, 11 and 12
      find("input[type=search]").send_keys(:down, :enter)
    end
    assert_equal "Bay 10", shown(to)
    assert page.evaluate_script("document.activeElement === document.querySelector('#to_location_id + .select-trigger')")

    to.send_keys(:down)
    assert_selector ".select-pop:popover-open"
    find(".select-pop:popover-open input[type=search]").send_keys(:escape)
    assert_no_selector ".select-pop:popover-open"
    assert_equal "Bay 10", shown(to), "Escape leaves the choice alone"

    page.execute_script("document.getElementById('to_location_id').value = '#{@bays[2].id}'")
    assert_equal "Bay 03", shown(to)
  end

  test "a phone gets a full-screen list" do
    page.current_window.resize_to(390, 844)
    visit in_org(@org, "/transfers/new?item_id=#{@gloves.id}&from_location_id=#{@from.id}")
    find("#to_location_id + .select-trigger").click
    assert_selector ".select-pop:popover-open"
    width, viewport = page.evaluate_script("[document.querySelector('.select-pop:popover-open').getBoundingClientRect().width, document.documentElement.clientWidth]")
    assert_equal viewport, width
    find(".select-pop:popover-open button[aria-label=Close]").click
    assert_no_selector ".select-pop:popover-open"
  ensure
    page.current_window.resize_to(1400, 1000) # the browser is shared with the tests that follow
  end

  test "the organization's time zone is chosen by searching" do
    visit in_org(@org, "/settings/organization")
    find("select[name='organization[time_zone]'] + .select-trigger").click
    within(".select-pop:popover-open") do
      find("input[type=search]").send_keys("tokyo")
      find("[role=option]", text: "Tokyo", match: :first).click
    end
    click_on "Save settings"
    assert_text "saved", wait: 5
    assert_equal "Tokyo", @org.reload.time_zone
  end
end
