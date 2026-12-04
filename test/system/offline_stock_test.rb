require "application_system_test_case"

# Moving stock, logging what's damaged, updating stock and restocking with no connection (ADR-049): the screens are
# drawn from what the device keeps, each change is queued there and counts in what it shows, and it's sent once the
# connection is back. What the server refuses is listed with why until it's cleared.
class OfflineStockTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van 2", kind: "vehicle")
    @gloves = create_item(@org, name: "Gloves")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    @tape = create_item(@org, name: "Tape")
    stock!(@gloves, @shop, 10, actor: @owner)
    stock!(@tape, @shop, 4, actor: @owner)
    sign_in_as @user
  end

  def quantity(item, location) = StockLevel.where(item:, location:).sum(:quantity).to_i

  def open_offline(path)
    page.execute_script("location.assign('#{in_org(@org, path)}')")
  end

  def choose_item(name)
    fill_in "Find an item", with: name
    click_on name
  end

  test "a move, a write-off and a stock update made offline count on the device and reach the server once" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/transfers/new /waste /adjustments/new /offline/changes])
    go_offline

    open_offline("/transfers/new")
    assert_selector "h1", text: "Move stock"
    assert_text "No connection: what you save here is kept on this device"
    choose_item "Gloves"
    select "Van 2", from: "To"
    fill_in "Quantity", with: "3"
    click_on "Move"
    assert_text "Saved on this device: moved 3 ea of Gloves from Shop to Van 2."
    assert_text "1 change waiting to send"
    assert_empty axe_violations, "the move screen drawn offline"

    open_offline("/waste")
    assert_selector "h1", text: "Damaged or lost"
    fill_in "Find an item", with: "GLOVE-1"
    click_on "Gloves"
    fill_in "Quantity", with: "2"
    find("label", text: "Damaged").click
    select "Shop", from: "From"
    click_on "Damaged or lost"
    assert_text "Saved on this device: logged 2 ea of Gloves as damaged."

    open_offline("/adjustments/new")
    choose_item "Tape"
    find("label", text: "Set to").click
    fill_in "Quantity", with: "6"
    fill_in "Note", with: "Found a box"
    click_on "Save"
    assert_text "Saved on this device: set Tape at Shop to 6 ea."
    assert_text "3 changes waiting to send"

    open_offline("/items/#{@gloves.id}")
    within("section", text: "Where it is") { assert_text "Shop\n5 ea"; assert_text "Van 2\n3 ea" }

    open_offline("/offline/changes")
    assert_text "3 waiting to send"
    assert_text "Moved 3 ea of Gloves from Shop to Van 2"

    go_online
    Timeout.timeout(10) { sleep 0.2 until quantity(@gloves, @van) == 3 && quantity(@tape, @shop) == 6 }
    assert_equal 5, quantity(@gloves, @shop)
    assert_text "Nothing waiting to send", wait: 5
    assert_no_selector "[data-offline-changes-target=status]"
    assert_no_text "You're offline"
    assert_equal 1, StockMovement.where(item: @gloves, reason: "damage").count, "sent once"
  end

  test "a change the server can't apply is listed with why until it's cleared" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/transfers/new /offline/changes])
    stock!(@gloves, @shop, -9, actor: @owner) # someone else, while this device still thinks there are 10
    go_offline

    open_offline("/transfers/new")
    choose_item "Gloves"
    select "Van 2", from: "To"
    fill_in "Quantity", with: "5"
    click_on "Move"
    assert_text "Saved on this device"

    go_online
    assert_text "1 couldn't be applied", wait: 10
    click_on "See them"
    assert_text "1 change couldn't be applied"
    assert_text "Moved 5 ea of Gloves from Shop to Van 2"
    assert_text(/only 1|not enough|insufficient/i)
    click_on "Clear these"
    assert_text "Nothing waiting to send"
    assert_no_text "couldn't be applied"
    assert_equal 1, quantity(@gloves, @shop)
  end

  test "using stock on a job offline, and bringing some back" do
    @org.update!(features: @org.features | %w[jobs])
    job = @org.jobs.create!(name: "Smith bathroom", status: "active")
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/use])
    go_offline

    open_offline("/use")
    choose_item "Tape"
    select "#{job.reference} · Smith bathroom", from: "Job"
    fill_in "Quantity", with: "3"
    click_on "Use stock"
    assert_text "Saved on this device: used 3 ea of Tape (#{job.reference})."
    choose_item "Tape"
    fill_in "Quantity", with: "1"
    check "Brought back unused"
    click_on "Use stock"
    assert_text "Saved on this device: brought back 1 ea of Tape."

    go_online
    Timeout.timeout(10) { sleep 0.2 until quantity(@tape, @shop) == 2 }
    assert_equal [ job ], StockMovement.where(item: @tape, reason: "usage").map { |m| m.stock_transaction.job }
  end

  test "restocking a van to its minimums offline" do
    @org.reorder_levels.create!(item: @gloves, location: @van, min_quantity: 4)
    @org.reorder_levels.create!(item: @tape, location: @van, min_quantity: 2, reorder_quantity: 3)
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/restock])
    go_offline

    open_offline("/restock")
    assert_selector "h1", text: "Restock"
    assert_text "0 ea here · minimum 4 ea"
    click_on "Move all 2"
    assert_text "Saved on this device: moved 4 ea Gloves, 3 ea Tape to Van 2."
    assert_text "Everything here is at or above its minimum"

    go_online
    Timeout.timeout(10) { sleep 0.2 until quantity(@gloves, @van) == 4 && quantity(@tape, @van) == 3 }
  end
end
