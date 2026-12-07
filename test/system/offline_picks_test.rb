require "application_system_test_case"

# Picking with no connection (ADR-051): an open pick list is kept on the device, picks typed or scanned and
# completing the list wait there, and they're applied in order once the connection is back.
class OfflinePicksTest < ApplicationSystemTestCase
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[pick_lists])
    @shop = create_location(@org, name: "Shop")
    @gloves = create_item(@org, name: "Gloves")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    @tape = create_item(@org, name: "Tape")
    stock!(@gloves, @shop, 10, actor: @owner)
    stock!(@tape, @shop, 5, actor: @owner)
    @list = @org.pick_lists.create!(name: "Van kit")
    @list.lines.create!(item: @gloves, location: @shop, quantity_requested: 2)
    @list.lines.create!(item: @tape, location: @shop, quantity_requested: 3)
    Picking::Workflow.ready!(list: @list, actor: @owner)
    sign_in_as @user
  end

  test "picks and completing the list wait on the device and are applied once the connection is back" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/pick_lists])
    visit in_org(@org, "/pick_lists")
    path = in_org(@org, "/pick_lists/#{@list.id}")
    Timeout.timeout(10) do
      sleep 0.1 until page.evaluate_async_script("caches.open('pages-v1').then(c => c.keys()).then(k => arguments[1](k.some(r => new URL(r.url).pathname === arguments[0])))", path)
    end
    go_offline

    page.execute_script("location.reload()")
    click_on "#{@list.reference} · Van kit"
    find("input[aria-label='Picked quantity of Tape']").fill_in with: "3"
    find("input[aria-label='Picked quantity of Tape']").send_keys(:enter)
    assert_text "Saved on this device: Tape: 3 of 3.", wait: 10 # written to the device first; slow on a busy machine
    2.times { page.execute_script("dispatchEvent(new CustomEvent('scanner:scanned', { detail: { code: 'GLOVE-1', mode: 'pick' } }))") }
    assert_text "Saved on this device: Gloves: 2 of 2.", wait: 10 # written to the device first; slow on a busy machine
    assert_selector "[data-pick-session-target='progress']", text: "100"

    page.execute_script("location.reload()") # opened again offline: as it was left
    assert_equal "2", find("input[aria-label='Picked quantity of Gloves']").value

    accept_confirm { click_on "Complete pick list" }
    assert_text "Saved on this device: completed #{@list.reference}."
    assert_text "4 changes waiting to send"

    go_online
    Timeout.timeout(15) { sleep 0.2 until @list.reload.completed? }
    assert_equal [ 8, 2 ], [ @gloves, @tape ].map { |item| StockLevel.where(item:, location: @shop).sum(:quantity).to_i }
  end
end
