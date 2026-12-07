require "application_system_test_case"

# One line at a time with the tally clicker (walk_controller.js, counter_controller.js, ADR-058) outside counting:
# receiving a delivery and picking, as on a phone (a touch screen), where it's what opens first and the choice is
# remembered. A computer opens on the list. Counting does the same (counting_test).
class OneAtATimeTest < ApplicationSystemTestCase
  include AccessibilityAudit

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[purchasing pick_lists])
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
    3.times { find("button", exact_text: "+1").click }
    assert_selector "[data-counter-target='wheels'][data-value='3']"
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
    assert_text "Received into Shop."
    assert_equal [ 3, 4 ], [ tape_line, gloves_line ].map { |line| line.reload.quantity_received.to_i }
  end

  test "picking: each press is a pick, up to what's requested, and a drag is one pick" do
    stock!(@gloves, @shop, 10, actor: @owner)
    stock!(@tape, @shop, 5, actor: @owner)
    list = @org.pick_lists.create!(name: "Van kit")
    gloves = list.lines.create!(item: @gloves, location: @shop, quantity_requested: 2)
    tape = list.lines.create!(item: @tape, location: @shop, quantity_requested: 3)
    Picking::Workflow.ready!(list:, actor: @owner)
    visit in_org(@org, "/pick_lists/#{list.id}")

    assert_selector "button[aria-pressed='true']", text: "One at a time"
    assert_selector "[data-walk-target='position']", text: /Item 1 of 2\s*: Gloves\s*· 2 to go/
    assert_text "2 ea to pick"
    assert_accessible "picking, one at a time"
    3.times { find("button", exact_text: "+1").click }
    assert_text "That's all 2 ea on this list."
    assert_selector "[data-counter-target='wheels'][data-value='2']"
    Timeout.timeout(5) { sleep 0.05 until gloves.reload.quantity_picked == 2 }
    assert_selector "[data-walk-target='position']", text: /Item 1 of 2.*1 to go/m
    click_on "Next item"

    assert_text "3 ea to pick"
    wheel = find("[data-counter-target='ribs']")
    page.driver.browser.action.move_to(wheel.native).click_and_hold.move_by(48, 0).release.perform
    assert_selector "[data-counter-target='wheels'][data-value='3']"
    Timeout.timeout(5) { sleep 0.05 until tape.reload.quantity_picked == 3 }
    assert_selector "[data-pick-session-target='progress']", text: "100"
    find("button[aria-label='One less']").click
    Timeout.timeout(5) { sleep 0.05 until tape.reload.quantity_picked == 2 }
    assert_selector "[data-walk-target='position']", text: /Item 2 of 2.*1 to go/m
    click_on "Finish"
    within("[data-walk-target='panel']") do
      assert_selector "h2", text: "That's the end of the list"
      assert_text "1 item still to do. Anything not picked is recorded as short."
      assert_button "Complete pick list"
      click_on "Go to it"
    end
    assert_text "3 ea to pick"

    click_on "List"
    assert_equal "2", find("input[aria-label='Picked quantity of Tape']").value
    assert_equal "list", page.evaluate_script("localStorage.getItem('magpie:walk-mode:pick')")
    visit in_org(@org, "/pick_lists/#{list.id}") # remembered on a touch screen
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
