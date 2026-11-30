require "application_system_test_case"

class LocationsTreeSystemTest < ApplicationSystemTestCase
  setup do
    @org, @user, = setup_org
    @warehouses = 2.times.map { |w| create_location(@org, name: "Warehouse #{w + 1}") }
    @warehouses.each { |w| 8.times { |b| create_location(@org, name: "Bin #{w.name[-1]}-#{b + 1}", parent: w) } }
    @shelf = create_location(@org, name: "Shelf Ü", parent: Location.find_by!(name: "Bin 2-3"))
    sign_in_as @user
  end

  test "open and close parents, expand or collapse all, and filter" do
    visit in_org(@org, "/locations")
    assert_link "Warehouse 1"
    assert_no_link "Bin 1-1"

    find("button[aria-label='Sublocations of Warehouse 1']").click
    assert_link "Bin 1-1"
    assert_selector "button[aria-label='Sublocations of Warehouse 1'][aria-expanded=true]"
    assert_no_link "Bin 2-1"

    # Back from a location keeps what was open.
    click_on "Bin 1-2"
    assert_selector "h1", text: "Bin 1-2"
    go_back
    assert_link "Bin 1-1"
    assert_no_link "Bin 2-1"

    click_on "Collapse all"
    assert_no_link "Bin 1-1"
    click_on "Expand all"
    assert_link "Bin 2-1"
    assert_link "Shelf Ü"
    click_on "Collapse all"

    # A match shows with its parents, however collapsed; accents don't matter.
    fill_in "Filter locations", with: "shelf u"
    assert_link "Shelf Ü"
    assert_link "Bin 2-3"
    assert_link "Warehouse 2"
    assert_no_link "Warehouse 1"
    assert_no_link "Bin 2-1"
    assert_selector "[role=status]", text: "1 location matches", visible: :all

    fill_in "Filter locations", with: "nothing like this"
    assert_text 'No locations match "nothing like this".'

    find_field("Filter locations").send_keys(:escape)
    assert_link "Warehouse 1"
    assert_no_link "Bin 1-1" # back to all collapsed
  end
end
