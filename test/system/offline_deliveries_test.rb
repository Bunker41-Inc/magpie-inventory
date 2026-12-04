require "application_system_test_case"

# Checking a delivery in with no connection (ADR-051): the Deliveries screen and each order's receiving screen are
# kept on the device, the receipt waits there, counts in what the device shows, and is received once when the
# connection is back.
class OfflineDeliveriesTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[purchasing])
    @shop = create_location(@org, name: "Shop")
    @tape = create_item(@org, name: "Tape")
    stock!(@tape, @shop, 2, actor: @owner)
    @po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Supplier"), ship_to_location: @shop)
    @po.lines.create!(organization: @org, item: @tape, quantity_ordered: 10, unit_cost: 2)
    @po.update_columns(status: "ordered", ordered_at: Time.current)
    sign_in_as @user
  end

  test "a delivery checked in offline waits on the device and is received once the connection is back" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: [ "Tape" ], screens: %w[/deliveries])
    visit in_org(@org, "/deliveries")
    receive_path = in_org(@org, "/purchase_orders/#{@po.id}/receipts/new")
    Timeout.timeout(10) do
      sleep 0.1 until page.evaluate_async_script("caches.open('pages-v1').then(c => c.keys()).then(k => arguments[1](k.some(r => new URL(r.url).pathname === arguments[0])))", receive_path)
    end
    go_offline

    page.execute_script("location.reload()")
    assert_text "Supplier"
    click_on "Supplier"
    assert_selector "h1", text: "Receive #{@po.reference}"
    find("input[aria-label='Arrived quantity of Tape']").fill_in with: "6"
    click_on "Add to stock"
    assert_text "Saved on this device: received #{@po.reference} from Supplier."
    assert_text "1 change waiting to send"
    assert_empty axe_violations, "the receiving screen offline"

    page.execute_script("location.assign('#{in_org(@org, "/items/#{@tape.id}")}')")
    within("section", text: "On hand") { assert_text "8" }

    go_online
    Timeout.timeout(10) { sleep 0.2 until StockLevel.where(item: @tape, location: @shop).sum(:quantity) == 8 }
    assert_equal 1, @po.receipts.count
    assert_equal "partially_received", @po.reload.status
  end
end
