require "test_helper"

# Move before you buy (Inventory::Rebalance, ADR-027) and how it changes the
# reorder list.
class RebalanceTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @warehouse = create_location(@org, name: "Warehouse")
    @north = create_location(@org, name: "North store", kind: "store")
    @south = create_location(@org, name: "South store", kind: "store")
    @vendor = @org.vendors.create!(name: "Supply Co")
    @gloves = create_item(@org, name: "Gloves", vendor: @vendor, cost: "2")
  end

  def minimum(location, min, reorder = nil, item: @gloves) = @org.reorder_levels.create!(item:, location:, min_quantity: min, reorder_quantity: reorder)
  def reorder(**) = Purchasing::ReorderSuggestions.new(@org, membership: @owner, **)
  def moves(**) = reorder(**).moves.map { |m| [ m.item.name, m.from.name, m.to.name, m.quantity ] }

  test "a store below its minimum is filled from stock that has no minimum, and nothing is bought" do
    stock!(@gloves, @warehouse, 100, actor: @owner)
    stock!(@gloves, @north, 2, actor: @owner)
    minimum(@north, 10, 20)

    assert_equal [ [ "Gloves", "Warehouse", "North store", 20 ] ], moves
    assert_empty reorder.call, "the move covers it"
    off = reorder(moves: false)
    assert_empty off.moves
    assert_equal [ 20 ], off.call.map(&:suggested), "with moves off, it's bought"
  end

  test "a source keeps above its own minimum, and only the rest is bought" do
    stock!(@gloves, @north, 2, actor: @owner)
    stock!(@gloves, @south, 9, actor: @owner)
    minimum(@north, 10)
    minimum(@south, 5)

    assert_equal [ [ "Gloves", "South store", "North store", 3 ] ], moves, "South keeps 6, above its minimum of 5"
    suggestion = reorder.call.sole
    assert_equal [ 3, 5 ], [ suggestion.moving, suggestion.suggested ], "8 short, 3 moved, 5 bought"
  end

  test "minimums around a source count, stock inside the destination stays, and deeper places go first" do
    building = create_location(@org, name: "Building")
    room = create_location(@org, name: "Room", parent: building)
    shelf = create_location(@org, name: "Shelf", parent: @warehouse)
    stock!(@gloves, shelf, 30, actor: @owner)
    stock!(@gloves, building, 1, actor: @owner)
    minimum(@warehouse, 20) # the shelf is inside the warehouse: 9 can go
    minimum(building, 3)
    minimum(room, 4)

    assert_equal [ [ "Shelf", "Room", 4 ] ], reorder.moves.map { |m| [ m.from.name, m.to.name, m.quantity ] },
                 "the room gets 4 from the shelf, which also lifts the building around it to 5"
    assert_empty reorder.call

    @org.reorder_levels.find_by!(location: room).update!(min_quantity: 15) # 15 short now: 9 can come from the shelf
    assert_equal [ [ "Shelf", "Room", 9 ], [ "Building", "Room", 1 ] ], reorder.moves.map { |m| [ m.from.name, m.to.name, m.quantity ] },
                 "the building's own stock can go into the room inside it"
    assert_equal [ [ "Room", 5 ] ], reorder.call.select(&:location).map { |s| [ s.location.name, s.suggested ] }
  end

  test "reserved stock stays put" do
    stock!(@gloves, @warehouse, 10, actor: @owner)
    stock!(@gloves, @north, 2, actor: @owner)
    minimum(@north, 10)
    @org.pick_lists.create!(name: "Order 12").reservations.create!(organization: @org, item: @gloves, location: @warehouse, quantity: 6)
    assert_equal [ [ "Gloves", "Warehouse", "North store", 4 ] ], moves
    assert_equal [ 4 ], reorder.call.map(&:suggested), "8 short: 4 moved, 4 bought"
  end

  test "stock is only taken from places the member can see" do
    stock!(@gloves, @warehouse, 50, actor: @owner)
    stock!(@gloves, @north, 1, actor: @owner)
    minimum(@north, 5)
    north_only = add_member(@org, nil, "admin", locations: [ @north ])
    assert_empty Purchasing::ReorderSuggestions.new(@org, membership: north_only).moves, "they can't see the warehouse"
    assert_equal [ 4 ], Purchasing::ReorderSuggestions.new(@org, membership: north_only).call.map(&:suggested), "so they buy it"
    assert_equal 1, reorder.moves.size, "the owner can move it"
  end

  test "decimal items keep the smallest step above a source's minimum" do
    metres = @org.units.find_or_create_by!(name: "metre") { |u| u.abbreviation = "m"; u.decimal_places = 2 }
    cable = create_item(@org, name: "Cable", unit: metres, vendor: @vendor)
    stock!(cable, @north, 1, actor: @owner)
    stock!(cable, @south, BigDecimal("10.5"), actor: @owner)
    minimum(@north, 5, item: cable)
    minimum(@south, 10, item: cable)
    assert_equal [ [ "Cable", "South store", "North store", BigDecimal("0.49") ] ], moves
  end
end
