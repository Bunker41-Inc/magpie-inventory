require "application_system_test_case"

# Serial numbers scanned while receiving (ADR-030).
class TrackedStockSystemTest < ApplicationSystemTestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[purchasing lots serials])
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
end
