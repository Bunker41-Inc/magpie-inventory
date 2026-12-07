require "application_system_test_case"

# A weak signal (ADR-054): when the server is slow to answer, a page the device keeps is shown from the device after a
# few seconds instead of leaving the screen waiting, and a page it doesn't keep waits for the server.
class WeakSignalTest < ApplicationSystemTestCase
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @owner = setup_org
    @store = create_location(@org, name: "Store")
    @milk = create_item(@org, name: "Oat milk")
    stock!(@milk, @store, 3, actor: @owner)
    sign_in_as @user
  end

  test "a page the device keeps is shown from it when the server is slow, and from the server once it's quick again" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: [ "Oat milk" ])
    weak_signal(8)

    page.execute_script("Turbo.visit('#{in_org(@org, "/items/#{@milk.id}")}')")
    # Well before the server's answer, which takes 8 seconds.
    assert_text "No connection: this is what's kept on this device", wait: 6
    assert_selector "h1", text: "Oat milk"
    assert_selector "#offline-banner", visible: true, text: "Weak signal. This is the copy on this device."

    strong_signal
    page.execute_script("Turbo.visit('#{in_org(@org, "/items")}')")
    assert_link "Oat milk"
    assert_no_text "No connection"
    assert_selector "#offline-banner", visible: :hidden
  end

  test "a page the device doesn't keep waits for the server rather than showing the offline page" do
    visit in_org(@org, "/items")
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("!!navigator.serviceWorker?.controller") }
    weak_signal(4)

    page.execute_script("location.assign('#{in_org(@org, "/locations")}')")
    assert_selector "h1", text: "Locations", wait: 10
    assert_no_text "You're offline"
  end
end
