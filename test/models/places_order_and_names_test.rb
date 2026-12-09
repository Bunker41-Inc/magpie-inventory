require "test_helper"

# Places in a tree, numbers counting up, named by as much of their path as tells them apart; and ranges of names
# spelled out when adding several (ADR-073).
class PlacesOrderAndNamesTest < ActiveSupport::TestCase
  setup do
    @org, = setup_org
    @stores = create_location(@org, name: "Stores")
    @aisle10 = create_location(@org, name: "Aisle 10", parent: @stores)
    @aisle2 = create_location(@org, name: "Aisle 2", parent: @stores)
    @receiving = create_location(@org, name: "receiving", parent: @stores)
    @shelf_b10 = create_location(@org, name: "Shelf B", parent: @aisle10)
    @shelf_b2 = create_location(@org, name: "Shelf B", parent: @aisle2)
    @shelf_a2 = create_location(@org, name: "Shelf A", parent: @aisle2)
    @van = create_location(@org, name: "Van 1", kind: "vehicle")
  end

  def labels = Locations::Labels.new(@org)

  test "places go in a tree: each place, then the places inside it, numbers counting up" do
    expected = [ @stores, @aisle2, @shelf_a2, @shelf_b2, @aisle10, @shelf_b10, @receiving, @van ]
    assert_equal expected, @org.locations.ordered.to_a
    assert_equal expected, labels.sort(@org.locations.to_a.shuffle)
  end

  test "a place's position comes before its name" do
    @receiving.update!(position: -1)
    assert_equal [ @stores, @receiving, @aisle2 ], @org.locations.ordered.first(3)
  end

  test "a place is named by the end of its path no other place shares, or its full path" do
    l = labels
    assert_equal "Aisle 2 › Shelf B", l.short(@shelf_b2)
    assert_equal "Shelf A", l.short(@shelf_a2)
    assert_equal "receiving", l.short(@receiving)
    assert_equal "Stores › Aisle 2 › Shelf B", l.full(@shelf_b2)
    assert_equal "Van 1", l.short(@van)
  end

  test "the natural key counts numbers up, whatever zeros they start with" do
    key = Locations::Labels.method(:natural_key)
    assert_equal [ "bin 2", "Bin 9", "Bin 10", "Bin 100" ], [ "Bin 10", "Bin 100", "Bin 9", "bin 2" ].sort_by(&key)
    assert_equal key.("Bin 10"), key.("Bin 010")
    [ "Aisle 007 Shelf 12", "Bin 9", "Dock" ].each do |name|
      assert_equal key.(name), Location.connection.select_value(Location.sanitize_sql_array([ "SELECT magpie_natural_key(?)", name ])), "the database's sort is the same"
    end
  end

  test "ranges are spelled out: numbers, zeros kept, letters, codes and every pair" do
    names = ->(text) { Locations::NameList.new(text).names }
    assert_equal (1..12).map { |n| "Bin #{n}" }, names.("Bin 1-12")
    assert_equal %w[Bin\ 08 Bin\ 09 Bin\ 10], names.("Bin 08-10")
    assert_equal %w[A1 A2 A3], names.("A1-A3")
    assert_equal [ "Shelf A", "Shelf B", "Shelf C" ], names.("Shelf A – C")
    assert_equal [ "Shelf C", "Shelf B", "Shelf A" ], names.("Shelf C-A")
    assert_equal [ "Aisle 1 Shelf A", "Aisle 1 Shelf B", "Aisle 2 Shelf A", "Aisle 2 Shelf B" ], names.("Aisle 1-2 Shelf A-B")
    assert_equal [ "Receiving", "Bin 1", "Bin 2" ], names.("Receiving\n\n  Bin 1-2 \nBin 2")
  end

  test "names that only look like ranges stay as typed" do
    names = ->(text) { Locations::NameList.new(text).names }
    assert_equal [ "Walk-in cooler" ], names.("Walk-in cooler")
    assert_equal [ "X-ray room" ], names.("X-ray room")
    assert_equal [ "Bay 3-3" ], names.("Bay 3-3")
    assert_equal [ "Room a-B" ], names.("Room a-B")
  end

  test "more than 200 at once is refused, with how many it would be" do
    list = Locations::NameList.new("Bin 1-150\nShelf 1-60")
    assert_empty list.names
    assert_equal "That's 210 places. Add up to 200 at a time.", list.error
    assert_equal "That's 1,000,000 places. Add up to 200 at a time.", Locations::NameList.new("Bin 1-1000000").error
  end
end
