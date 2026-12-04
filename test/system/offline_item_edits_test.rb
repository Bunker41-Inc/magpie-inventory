require "application_system_test_case"

# Adding and editing items with no connection (ADR-050): saved on the device, shown there straight away (an added
# item can be moved before it reaches Magpie), and sent once the connection is back. A field someone else changed
# meanwhile stays as they made it, and the edit is listed on "Waiting to send" with what was typed.
class OfflineItemEditsTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @owner = setup_org
    @org.units.create!(name: "Each", abbreviation: "ea", decimal_places: 0)
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van 2")
    @milk = create_item(@org, name: "Oat milk", min_quantity: 4)
    stock!(@milk, @shop, 6, actor: @owner)
    sign_in_as @user
  end

  def open_offline(path) = page.execute_script("location.assign('#{in_org(@org, path)}')")

  test "an item added offline shows on the device, can be moved there, and reaches Magpie once" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: [ "Oat milk" ], screens: %w[/items/new /transfers/new /items/:id/edit])
    go_offline

    open_offline("/items/new")
    assert_selector "h1", text: "Add item"
    fill_in "Name", with: "Cold brew"
    fill_in "SKU", with: "CB-1"
    fill_in "Barcodes", with: "CB-001"
    fill_in "Starting quantity", with: "10"
    select "Shop", from: "At"
    click_on "Add item"
    assert_text "Saved on this device: Cold brew added."
    assert_empty axe_violations, "the add item form drawn offline"

    click_on "Open it"
    assert_selector "h1", text: "Cold brew"
    assert_text "Waiting to send"
    within("section", text: "Where it is") { assert_text "Shop\n10 ea" }

    open_offline("/transfers/new")
    fill_in "Find an item", with: "CB-001"
    click_on "Cold brew"
    select "Van 2", from: "To"
    fill_in "Quantity", with: "3"
    click_on "Move"
    assert_text "Saved on this device: moved 3 ea of Cold brew from Shop to Van 2."

    go_online
    Timeout.timeout(10) { sleep 0.2 until (item = @org.items.find_by(name: "Cold brew")) && StockLevel.where(item:, location: @van).sum(:quantity) == 3 }
    item = @org.items.find_by!(name: "Cold brew")
    assert_equal [ "CB-1", [ "CB-001" ], 7 ], [ item.sku, item.item_barcodes.pluck(:value), StockLevel.where(item:, location: @shop).sum(:quantity).to_i ]
  end

  test "an offline edit keeps a field someone changed meanwhile as they made it, and says so" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: [ "Oat milk" ], screens: %w[/items/:id/edit])
    @milk.update!(name: "Oat milk (1 L)") # someone else, while this device still has "Oat milk"
    go_offline

    open_offline("/items/#{@milk.id}")
    click_on "Edit"
    assert_selector "h1", text: "Edit Oat milk"
    fill_in "Name", with: "Oat milk 1L"
    fill_in "Minimum", with: "8"
    click_on "Save"
    assert_text "Saved on this device: Oat milk 1L."
    click_on "Open it"
    assert_selector "h1", text: "Oat milk 1L"
    within("section", text: "On hand") { assert_text "Minimum 8 ea" }

    go_online
    assert_text "1 couldn't be applied", wait: 10
    click_on "See them"
    assert_text "Edited Oat milk 1L"
    assert_text "Name (you entered “Oat milk 1L”, it's “Oat milk (1 L)”)"
    @milk.reload
    assert_equal [ "Oat milk (1 L)", 8 ], [ @milk.name, @milk.min_quantity ], "the minimum, which nobody else changed, applied"
  end
end
