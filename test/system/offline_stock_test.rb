require "application_system_test_case"

# Moving stock, logging what's damaged, updating stock and restocking with no connection (ADR-049): the screens are
# drawn from what the device keeps, each change is queued there and counts in what it shows, and it's sent once the
# connection is back. What the server refuses is listed with why until it's cleared. The places, amounts and job
# reference start as online, and a form open when the connection goes keeps what was on it (ADR-075).
class OfflineStockTest < ApplicationSystemTestCase
  # The device's first download taking its time, so a test can leave the page before it's done.
  module SlowFirstCatalog
    mattr_accessor :delay

    def show
      if (seconds = SlowFirstCatalog.delay)
        SlowFirstCatalog.delay = nil
        sleep seconds
      end
      super
    end
  end
  OfflineCatalogsController.prepend(SlowFirstCatalog)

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
    assert_no_text "No signal"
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

  test "using stock on a job offline, with its job reference, and bringing some back" do
    @org.update!(use_case: "trades")
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/use])
    go_offline

    open_offline("/use")
    choose_item "Tape"
    fill_in "Job reference", with: "RO 4512"
    fill_in "Quantity", with: "3"
    click_button "Use on a job"
    assert_text "Saved on this device: used 3 ea of Tape (RO 4512)."
    choose_item "Tape"
    assert_field "Job reference", with: "RO 4512" # for the rest of the day, as online
    fill_in "Quantity", with: "1"
    check "Brought back unused"
    assert_selector "label", text: "Back to where?"
    click_button "Put back 1 ea"
    assert_text "Saved on this device: brought back 1 ea of Tape (RO 4512)."

    go_online
    Timeout.timeout(10) { sleep 0.2 until quantity(@tape, @shop) == 2 }
    assert_equal [ "RO 4512" ], StockMovement.where(item: @tape, reason: "usage").map { |m| m.stock_transaction.job_reference }
    assert_equal [ "RO 4512" ], StockMovement.where(item: @tape, reason: "return").map { |m| m.stock_transaction.job_reference }
  end

  test "a form open when the connection goes keeps what was on it, starts where online does, and says when it's sent" do
    @org.update!(use_case: "trades")
    annex = create_location(@org, name: "Annex") # first by name, and none of it there
    post_stock(@org, @owner, ledger_line(@tape, @shop, -1, "usage"), job_reference: "RO 9")
    visit in_org(@org, "/use?item_id=#{@gloves.id}")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/use])
    assert_field "Job reference", with: "RO 9"
    fill_in "How much? (ea)", with: "3"
    go_offline

    assert_text "No connection: what you save here is kept on this device"
    assert_no_text "null"
    assert_field "Quantity", with: "3"
    assert_select "From", selected: "Shop · 10 ea"
    assert_field "Job reference", with: "RO 9"
    assert_no_selector "option[value='#{annex.id}']:checked"
    click_button "Use on a job"
    assert_text "Saved on this device: used 3 ea of Gloves (RO 9). It's sent when you're back online."

    go_online
    assert_text "Sent ✓: used 3 ea of Gloves (RO 9).", wait: 10
    assert_text "Back online: what you save here is sent straight away."
    assert_equal 7, quantity(@gloves, @shop)
  end

  test "offline place lists put where it is first, with how much, and say when there isn't that much" do
    rack = create_location(@org, name: "Rack", parent: @shop)
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/use /transfers/new])
    go_offline

    open_offline("/use")
    choose_item "Tape"
    assert_no_text "null"
    groups = page.all("select optgroup").map { |group| [ group[:label], group.all("option").map(&:text) ] }
    assert_equal [ [ "Where it is", [ "Shop · 4 ea" ] ], [ "Your recent places", [] ], [ "Other places", [ "Shop › Rack", "Van 2" ] ] ].reject { |_, list| list.empty? }, groups
    fill_in "Quantity", with: "9"
    assert_text "Only 4 ea here"
    fill_in "Quantity", with: "4"
    assert_no_text "Only 4 ea here"
    assert_empty axe_violations, "Use drawn offline"

    open_offline("/transfers/new")
    choose_item "Gloves"
    select "Van 2", from: "To"
    fill_in "Quantity", with: "2"
    click_on "Move"
    assert_text "Saved on this device: moved 2 ea of Gloves from Shop to Van 2."
    choose_item "Tape"
    assert_select "To", selected: "Choose a location"
    assert rack
  end

  test "adding a delivery offline asks only how many, the lot and its expiry" do
    @org.update!(features: @org.features | %w[lots])
    fridge = create_location(@org, name: "Fridge")
    milk = create_item(@org, name: "Oat milk", track_expiry: true)
    visit in_org(@org, "/items")
    wait_for_device_copy(items: [ "Gloves", "Oat milk", "Tape" ], screens: %w[/adjustments/new])
    go_offline

    open_offline("/adjustments/new?change=add&return_to=deliveries&item_id=#{milk.id}")
    assert_selector "h1", text: "Add what came in"
    assert_no_text "What happened?"
    assert_no_field "Note"
    select "Fridge", from: "Where did it go?"
    fill_in "How many came? (ea)", with: "6"
    fill_in "Lot number", with: "B15"
    click_on "Save"
    assert_text "Enter when lot B15 expires."
    fill_in "Expires", with: Date.new(2026, 12, 20)
    click_on "Save"
    assert_text "Saved on this device: added 6 ea of Oat milk, lot B15, to Fridge."

    go_online
    Timeout.timeout(10) { sleep 0.2 until quantity(milk, fridge) == 6 }
    lot = milk.lots.find_by!(number: "B15")
    assert_equal [ Date.new(2026, 12, 20), "receipt" ], [ lot.expires_on, StockMovement.find_by!(item: milk).reason ]
  end

  test "the first copy arrives even when the first page is left before it's done" do
    Rails.configuration.x.offline_sync_on_load = true
    SlowFirstCatalog.delay = 3
    visit in_org(@org, "/items")
    Timeout.timeout(10) { sleep 0.05 until SlowFirstCatalog.delay.nil? } # its download has started
    visit in_org(@org, "/locations")
    Timeout.timeout(15) { sleep 0.2 until device_names.sort == %w[Gloves Tape] }
    assert_equal %w[Gloves Tape], device_names.sort
  ensure
    Rails.configuration.x.offline_sync_on_load = false
    SlowFirstCatalog.delay = nil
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
