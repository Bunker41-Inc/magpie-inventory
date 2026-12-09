require "application_system_test_case"

# Finding things fast in the browser (ADR-073): the range preview when adding several places, Add item's warning as
# it's filled in, the item picker's correction and nearest names, and a part number found offline.
class FindingThingsTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @owner = setup_org
    @stores = create_location(@org, name: "Stores")
    @aisle = create_location(@org, name: "Aisle 01", parent: @stores)
    @shelf = create_location(@org, name: "Shelf A", parent: @aisle)
    create_location(@org, name: "Shelf A", parent: create_location(@org, name: "Aisle 02", parent: @stores))
    @filter = create_item(@org, name: "Oil filter, bypass spin-on (LF-11355)", sku: "OF-200", part_numbers: [ "P-554004" ])
    @bearing = create_item(@org, name: "Bearing 6203-2RS", sku: "BRG-6203")
    stock!(@filter, @shelf, 39, actor: @owner)
    sign_in_as @user
  end

  test "adding several places spells out a range before saving" do
    visit in_org(@org, "/locations/new")
    fill_in "Name", with: ""
    find("summary", text: "Adding several?").click
    fill_in "names", with: "Bin 1-12"
    assert_selector "#names-preview", text: "Adds 12 places: Bin 1, Bin 2, Bin 3 … Bin 12"
    fill_in "names", with: "Bin 1-500"
    assert_selector "#names-preview.text-danger", text: "That's 500 places. Add up to 200 at a time."
    fill_in "names", with: "Shelf A-F"
    assert_selector "#names-preview", text: "Adds 6 places: Shelf A, Shelf B, Shelf C, Shelf D, Shelf E, Shelf F"
    assert_empty axe_violations, "the location form with a preview"
    click_on "Add location"
    assert_text "6 locations added."
    assert_equal %w[A B C D E F].map { |l| "Shelf #{l}" }, @org.locations.where(parent_id: nil).where("name LIKE 'Shelf _'").order(:name).pluck(:name)
  end

  test "Add item warns of an item already kept as it's typed, and still saves a second one" do
    visit in_org(@org, "/items/new")
    fill_in "Name", with: "oil filter bypass spin-on (LF-11355)"
    within "#duplicate-warning" do
      assert_text "Already have Oil filter, bypass spin-on (LF-11355) · 39 ea in Aisle 01 › Shelf A — open it?"
      assert_link "open it", href: in_org(@org, "/items/#{@filter.id}")
    end
    assert_empty axe_violations, "Add item with a warning"
    fill_in "Name", with: "Air filter"
    assert_no_selector "#duplicate-warning", visible: true
    fill_in "Name", with: "Spin-on filter"
    find("summary", text: "More details").click
    fill_in "Other part numbers", with: "p554004"
    assert_selector "#duplicate-warning", text: "Same part number P554004"
    click_on "Add item"
    assert_selector "h1", text: "Spin-on filter"
  end

  test "the item picker says what it searched instead, or offers the nearest names" do
    visit in_org(@org, "/reports/movements")
    find("summary", text: "Filters").click
    picker = find("input[role=combobox]")
    picker.fill_in with: "oil filtr"
    within("[role=listbox]") do
      assert_text "No items match “oil filtr”. Showing “oil filter”:"
      assert_selector "[role=option]", text: @filter.name
    end
    picker.fill_in with: "Baering 6203 2RZ"
    within("[role=listbox]") do
      assert_text "Did you mean:"
      assert_selector "[role=option]", text: @bearing.name
    end
  end

  test "offline, an item is found by its other part number, with or without the dash" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: [ @filter.name, @bearing.name ])
    go_offline
    page.execute_script("location.assign('#{in_org(@org, "/items")}')")
    assert_text "No connection: 2 items kept on this device."
    fill_in "Search items", with: "p554004"
    assert_text "No connection: 1 item kept on this device."
    assert_link @filter.name
    fill_in "Search items", with: "P-554004"
    assert_link @filter.name
    assert_no_link @bearing.name
  end
end
