require "application_system_test_case"

# One line at a time with the tally clicker (walk_controller.js, counter_controller.js, ADR-058) outside counting:
# receiving a delivery, as on a phone (a touch screen), where it's what opens first and the choice is
# remembered. A computer opens on the list. Counting does the same (counting_test).
class OneAtATimeTest < ApplicationSystemTestCase
  include AccessibilityAudit

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[purchasing])
    @shop = create_location(@org, name: "Shop")
    @gloves = create_item(@org, name: "Gloves")
    @tape = create_item(@org, name: "Tape")
    sign_in_as @user
    viewport(390, 844)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
  end

  teardown do
    page.execute_script("localStorage.clear()") rescue nil
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    reset_viewport
  end

  test "receiving: click and type what arrived one line at a time, then add it to stock as before" do
    po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Supplier"), ship_to_location: @shop)
    tape_line = po.lines.create!(organization: @org, item: @tape, quantity_ordered: 10, unit_cost: 2)
    gloves_line = po.lines.create!(organization: @org, item: @gloves, quantity_ordered: 4, unit_cost: 1)
    po.update_columns(status: "ordered", ordered_at: Time.current)
    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new")

    assert_selector "button[aria-pressed='true']", text: "One at a time"
    assert_text "Item 1 of 2"
    assert_text "Still expected 10 ea"
    assert_no_selector "td", text: "Gloves" # the other line is put away
    assert_accessible "receiving, one at a time"
    assert_selector "button[aria-label='One less'][aria-disabled='true']" # nothing to take off yet
    3.times { find("button", exact_text: "+1").click }
    assert_selector "[data-counter-target='wheels'][data-value='3']"
    assert_no_selector "button[aria-label='One less'][aria-disabled]"
    assert_equal "3", find("input[name='quantities[#{tape_line.id}]']", visible: false).value
    click_on "Next item"

    assert_text "Item 2 of 2"
    assert_text "Still expected 4 ea"
    find("button[aria-label='Type a number']").click
    fill_in "How many arrived?", with: "4"
    find_field("How many arrived?").send_keys(:enter) # sets the number; doesn't send the delivery
    assert_selector "[data-counter-target='wheels'][data-value='4']"
    assert_equal "4", find("input[name='quantities[#{gloves_line.id}]']", visible: false).value
    assert_equal 0, po.receipts.count
    click_on "List" # the boxes, filled in from the clicker
    assert_equal "3", find("input[aria-label='Arrived quantity of Tape']").value
    click_on "One at a time"

    # Finish: the end, with the page's own Add to stock right there.
    click_on "Finish"
    within("[data-walk-target='panel']") do
      assert_selector "h2", text: "That's every item"
      assert_text "Add notes below if you like."
      click_on "Add to stock"
    end
    assert_text "Received into Shop: 1 of 2 lines in."
    assert_equal [ 3, 4 ], [ tape_line, gloves_line ].map { |line| line.reload.quantity_received.to_i }
  end

  test "receiving: a drag of the thumbwheel counts, the end shows what's left, and a touch screen remembers the list" do
    po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Supplier"), ship_to_location: @shop)
    po.lines.create!(organization: @org, item: @tape, quantity_ordered: 10, unit_cost: 2)
    gloves_line = po.lines.create!(organization: @org, item: @gloves, quantity_ordered: 4, unit_cost: 1)
    po.update_columns(status: "ordered", ordered_at: Time.current)
    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new")

    assert_text "Still expected 10 ea"
    click_on "Next item" # the tape is left to do
    assert_text "Still expected 4 ea"
    wheel = find("[data-counter-target='ribs'][data-controller~='bridge--swipe-back']")
    page.driver.browser.action.move_to(wheel.native).click_and_hold.move_by(48, 0).release.perform
    assert_no_selector "[data-counter-target='wheels'][data-value='0']"
    assert_equal find("[data-counter-target='wheels']")["data-value"], find("input[name='quantities[#{gloves_line.id}]']", visible: false).value
    click_on "Finish"
    within("[data-walk-target='panel']") do
      assert_selector "h2", text: "That's the end of the list"
      assert_text "1 item still to do. Add notes below if you like."
      assert_button "Add to stock"
      click_on "Go to it"
    end
    assert_text "Still expected 10 ea"

    click_on "List"
    assert_equal "list", page.evaluate_script("localStorage.getItem('magpie:walk-mode:receive')")
    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new") # remembered on a touch screen
    assert_selector "button[aria-pressed='true']", text: "List"
  end

  test "a computer opens receiving on the list, every time" do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    reset_viewport
    po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Supplier"), ship_to_location: @shop)
    po.lines.create!(organization: @org, item: @tape, quantity_ordered: 10, unit_cost: 2)
    po.update_columns(status: "ordered", ordered_at: Time.current)
    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new")
    assert_selector "button[aria-pressed='true']", text: "List"
    assert_selector "input[aria-label='Arrived quantity of Tape']"
    click_on "One at a time"
    assert_text "Still expected 10 ea"
    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new")
    assert_selector "button[aria-pressed='true']", text: "List"
  end
end
