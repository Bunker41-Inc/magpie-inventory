require "application_system_test_case"

# Serial numbers scanned while receiving, and lots and serial numbers chosen
# while picking (ADR-030).
class TrackedStockSystemTest < ApplicationSystemTestCase
  include ActionView::RecordIdentifier

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[purchasing pick_lists lots serials])
    @shop = create_location(@org, name: "Shop")
    sign_in_as @user
  end

  # What the scanner (camera, keyboard scanner or the native apps) hands the page.
  def scan(code, mode:, context: nil)
    execute_script("window.dispatchEvent(new CustomEvent('scanner:scanned', { detail: #{{ code:, mode:, context: }.to_json} }))")
  end

  test "scanned serial numbers fill in the receipt" do
    turbo = create_item(@org, name: "Turbo", serialized: true)
    po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Acme"), ship_to_location: @shop)
    line = po.lines.create!(organization: @org, item: turbo, quantity_ordered: 3, unit_cost: 900)
    Purchasing::Workflow.submit!(po:, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po:, actor: @owner)

    visit in_org(@org, "/purchase_orders/#{po.id}/receipts/new")
    assert_selector "textarea#serials_#{line.id}"
    scan "T-100", mode: "receive", context: line.id
    scan "T-101", mode: "receive", context: line.id
    scan "t-100", mode: "receive", context: line.id
    assert_text "t-100 is already in the list"
    assert_equal "T-100\nT-101", find("textarea#serials_#{line.id}").value
    assert_equal "2", find("input[aria-label='Arrived quantity of Turbo']").value, "one unit per serial number"
    click_on "Add to stock"
    assert_text "Received into Shop"
    assert_equal %w[T-100 T-101], turbo.item_units.in_stock.order(:serial_number).pluck(:serial_number)
    assert po.reload.partially_received?
  end

  test "pick a lot other than the one suggested, and serial numbers by choosing and scanning" do
    oil = create_item(@org, name: "Oil", track_expiry: true)
    soon, later = [ [ "A", 1.month ], [ "B", 1.year ] ].map do |number, life|
      oil.lots.create!(organization: @org, number:, expires_on: life.from_now.to_date).tap { |lot| post_stock(@org, @owner, ledger_line(oil, @shop, 10, "initial", lot:)) }
    end
    radio = create_item(@org, name: "Radio", item_type: "equipment", serialized: true)
    %w[R-1 R-2 R-3].each do |serial|
      unit = radio.item_units.create!(organization: @org, serial_number: serial, status: "retired")
      post_stock(@org, @owner, ledger_line(radio, @shop, 1, "initial", item_unit: unit))
    end
    list = @org.pick_lists.create!(name: "Service kit")
    list.lines.create!(item: oil, location: @shop, quantity_requested: 4)
    radio_line = list.lines.create!(item: radio, location: @shop, quantity_requested: 2)
    Picking::Workflow.ready!(list:, actor: @owner)
    oil_line = list.lines.find_by!(item: oil)
    assert_equal soon, oil_line.lot

    visit in_org(@org, "/pick_lists/#{list.id}")
    within("##{dom_id(oil_line)}") { find("select[aria-label='Lot of Oil'] option", text: /\AB · /).select_option }
    assert_text "Oil · lot B: 0 of 4"
    within("##{dom_id(oil_line)}") { find("button[aria-label='Picked all of Oil']").click }
    assert_text "Oil · lot B: 4 of 4 ✓"

    within("##{dom_id(radio_line)}") { find("select[aria-label='Add a serial number of Radio']").select("R-1") }
    assert_selector "##{dom_id(radio_line)} li", text: "R-1"
    scan "R-3", mode: "pick"
    assert_selector "##{dom_id(radio_line)} li", text: "R-3"
    within("##{dom_id(radio_line)}") { find("button[aria-label='Remove R-1']").click }
    assert_no_selector "##{dom_id(radio_line)} li", text: "R-1"
    within("##{dom_id(radio_line)}") { find("select[aria-label='Add a serial number of Radio']").select("R-2") }
    assert_text "Radio · R-2: 2 of 2 ✓"

    accept_confirm { click_on "Complete pick list" }
    assert_text "Completed"
    assert_equal 6, level(oil, @shop, lot: later)
    assert_equal 10, level(oil, @shop, lot: soon)
    assert_equal %w[R-1], radio.item_units.in_stock.pluck(:serial_number)
  end
end
