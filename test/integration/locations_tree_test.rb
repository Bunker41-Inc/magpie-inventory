require "test_helper"

# The Locations page: a small tree opens fully; a large one starts with only
# the top level open and gets a filter and expand/collapse-all.
class LocationsTreeTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "a small tree opens fully, with no filter" do
    shop = create_location(@org, name: "Shop")
    floor = create_location(@org, name: "Floor 2", parent: shop)
    create_location(@org, name: "Bin C", parent: floor)
    truck = create_location(@org, name: "Truck 1")
    stock!(create_item(@org, name: "Drill"), truck, 2, actor: @org.memberships.first)
    stock!(create_item(@org, name: "Saw"), truck, 1, actor: @org.memberships.first)

    get locations_path(org)
    assert_select "input[name=filter]", count: 0
    assert_select "li[data-collapsed]", count: 0
    assert_select "button[aria-label=?][aria-expanded=true][aria-controls=?]", "Sublocations of Shop", "location-#{shop.id}-children"
    assert_select "ul#location-#{shop.id}-children ul#location-#{floor.id}-children a[href=?]", location_path(Location.find_by!(name: "Bin C"), **org)
    assert_select "button[aria-label=?]", "Sublocations of Truck 1", count: 0 # no sublocations, no button
    assert_select "a[href=?]", location_path(shop, **org), text: /Shop.*1 sublocation/m
    assert_select "a[href=?]", location_path(truck, **org), text: /Truck 1.*2 items/m
  end

  test "a large tree starts with the top level open and offers the filter" do
    warehouses = 2.times.map { |w| create_location(@org, name: "Warehouse #{w + 1}") }
    warehouses.each { |w| 8.times { |b| create_location(@org, name: "Bin #{b + 1}", parent: w) } }

    get locations_path(org)
    assert_select "input[name=filter][placeholder=?]", "Filter by name"
    assert_select "button", text: "Expand all"
    assert_select "button", text: "Collapse all"
    warehouses.each do |w|
      assert_select "li[data-collapsed] > div button[aria-label=?][aria-expanded=false]", "Sublocations of #{w.name}"
      assert_select "a[href=?]", location_path(w, **org), text: /8 sublocations/
    end
    assert_select "li[data-name]", count: 18 # every location is on the page, ready to filter
  end

  test "a restricted member sees each permitted location once, under its parent when both are permitted" do
    shop = create_location(@org, name: "Shop")
    floor = create_location(@org, name: "Floor 2", parent: shop)
    create_location(@org, name: "Elsewhere")
    member = add_member(@org, create_user, "member", locations: [ shop, floor ]).user
    sign_in member

    get locations_path(org)
    assert_select "li[data-name=Shop]", count: 1
    assert_select "li[data-name='Floor 2']", count: 1
    assert_select "ul#location-#{shop.id}-children li[data-name='Floor 2']"
    assert_select "li[data-name=Elsewhere]", count: 0
  end
end
