require "application_system_test_case"

# A lot found while counting, and hand scanners on the receiving screen
# (docs/DECISIONS.md ADR-041).
class LotsAndHandScansSystemTest < ApplicationSystemTestCase
  include ActionView::RecordIdentifier

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[purchasing lots serials])
    @shop = create_location(@org, name: "Shop")
    sign_in_as @user
  end

  # A USB scanner: a fast burst of keys ending in Enter, with nothing focused.
  def hand_scan(code)
    execute_script("document.activeElement.blur()")
    execute_script(<<~JS)
      for (const ch of #{code.to_json}) document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    JS
  end

  test "a scan with several lots here asks which, and Another lot here adds one that's new" do
    oil = create_item(@org, name: "Gear oil", track_lots: true)
    oil.item_barcodes.create!(organization: @org, value: "OIL-100")
    a1, b2 = %w[A1 B2].map do |number|
      oil.lots.create!(organization: @org, number:).tap { |lot| post_stock(@org, @owner, ledger_line(oil, @shop, 5, "receipt", lot:)) }
    end
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count

    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "##{dom_id(count.lines.find_by!(lot: a1))}"
    hand_scan "OIL-100"
    within("dialog[open]") do
      assert_text "Which lot of Gear oil?"
      assert_text "At Shop"
      click_on "B2"
      assert_equal "B2", find_field("Lot number").value
      assert_equal "1", find_field("How many").value
      click_on "Count it"
    end
    b2_line = count.lines.find_by!(lot: b2)
    assert_text "Gear oil · Shop: 1", wait: 5
    assert_equal 1, b2_line.reload.counted_quantity
    assert_selector "[data-count-session-target='sync']", text: "Saved"

    # Escape: nothing is counted, and the scan isn't left waiting on the device.
    hand_scan "OIL-100"
    assert_selector "dialog[open]", text: "Which lot of Gear oil?"
    find("dialog[open] input[name=lot_number]").send_keys(:escape)
    assert_text "That scan wasn't counted: no lot was chosen."
    assert_selector "[data-count-session-target='sync']", text: "Saved"

    within("##{dom_id(count.lines.find_by!(lot: a1))}") { click_on "Another lot here" }
    within("dialog[open]") do
      assert_text "Another lot of Gear oil"
      click_on "Count it"
      assert_text "Enter the lot number, or choose a lot above."
      fill_in "Lot number", with: "C3"
      fill_in "How many", with: "4"
      fill_in "Expires", with: Date.new(2027, 3, 1)
      click_on "Count it"
    end
    assert_text "Gear oil · lot C3 · Shop: 4", wait: 5
    c3 = oil.lots.find_by!(number: "C3")
    assert_equal Date.new(2027, 3, 1), c3.expires_on
    c3_line = count.lines.find_by!(lot: c3)
    assert_selector "##{dom_id(c3_line)}", text: "lot C3 · found during count"
    assert_equal 5, level(oil, @shop, lot: a1), "stock waits for the count to finish"
  end

  test "a hand scan on the receiving screen goes into the serial number box last used, and never leaves the page" do
    turbo = create_item(@org, name: "Turbo", serialized: true)
    pump = create_item(@org, name: "Pump", serialized: true)
    po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Acme"), ship_to_location: @shop)
    turbo_line = po.lines.create!(organization: @org, item: turbo, quantity_ordered: 2, unit_cost: 900)
    pump_line = po.lines.create!(organization: @org, item: pump, quantity_ordered: 1, unit_cost: 300)
    Purchasing::Workflow.submit!(po:, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po:, actor: @owner)

    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new")
    path = current_path
    hand_scan "T-100"
    within(".inline-tape") { assert_text "T-100 wasn't added"; assert_text "Choose Scan beside the item it belongs to, then scan again." }
    assert_equal path, current_path

    find("textarea#serials_#{pump_line.id}").click
    hand_scan "P-500"
    within(".inline-tape") { assert_text "Added to Pump · 1 of 1 entered" } # on the scanner head's tape too
    assert_equal "P-500", find("textarea#serials_#{pump_line.id}").value
    assert_no_text "wasn't added"

    find("textarea#serials_#{turbo_line.id}").click
    hand_scan "T-100"
    hand_scan "T-101"
    assert_equal "T-100\nT-101", find("textarea#serials_#{turbo_line.id}").value
    assert_equal "2", find("input[aria-label='Arrived quantity of Turbo']").value
    assert_equal path, current_path
  end
end
