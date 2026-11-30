require "test_helper"

# Counting in packs (ADR-026): pack rules, pack barcodes, entries that count
# packs (scanned or typed), offline replays, and ordering in packs.
class ItemPacksTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[purchasing])
    @shop = create_location(@org, name: "Shop")
    @gloves = create_item(@org, name: "Gloves")
    stock!(@gloves, @shop, 30, actor: @owner)
    @case = @gloves.item_packs.create!(organization: @org, name: "Case", quantity: 12)
    @gloves.item_barcodes.create!(organization: @org, value: "EACH-1")
    @gloves.item_barcodes.create!(organization: @org, value: "CASE-12", item_pack: @case)
    @count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    @line = @count.lines.find_by!(item: @gloves, location: @shop)
  end

  def entry(**) = Counts::RecordEntry.call(count: @count, actor: @owner, client_uuid: SecureRandom.uuid, **)

  test "a pack is more than one unit, fits the item's unit, and has a unique name; one pack is for ordering" do
    assert_not @gloves.item_packs.build(organization: @org, name: "Single", quantity: 1).valid?
    assert_not @gloves.item_packs.build(organization: @org, name: "Half", quantity: 0.5).valid?, "gloves are counted in whole numbers"
    assert_not @gloves.item_packs.build(organization: @org, name: "case", quantity: 24).valid?, "names are unique, ignoring case"
    kg = @org.units.create!(name: "Kilogram", abbreviation: "kg", decimal_places: 2)
    flour = create_item(@org, name: "Flour", unit: kg)
    assert flour.item_packs.build(organization: @org, name: "Small bag", quantity: 0.5).valid?

    box = @gloves.item_packs.create!(organization: @org, name: "Box", quantity: 6, for_ordering: true)
    pallet = @gloves.item_packs.create!(organization: @org, name: "Pallet", quantity: 480, for_ordering: true)
    assert_equal pallet, @gloves.reload.order_pack
    assert_not box.reload.for_ordering?
    assert_equal "Case (12 ea)", @case.label

    other = create_item(@org, name: "Tape")
    barcode = other.item_barcodes.build(organization: @org, value: "TAPE-CASE", item_pack: @case)
    assert_not barcode.valid?
  end

  test "the resolver says which pack a barcode is on" do
    resolution = Barcodes::Resolver.call(organization: @org, membership: @owner, value: "CASE-12")
    assert_equal [ @gloves, @case ], [ resolution.item, resolution.pack ]
    assert_nil Barcodes::Resolver.call(organization: @org, membership: @owner, value: "EACH-1").pack
  end

  test "scanning a pack's barcode counts the pack, however the code reaches the server" do
    result = entry(code: "CASE-12", location: @shop, source: "scan")
    assert_equal 12, result.line.reload.counted_quantity
    assert_equal({ @case.id.to_s => "1" }, result.entry.packs)

    entry(code: "CASE-12", location: @shop, quantity: "2", source: "scan") # "each scan adds 2"
    assert_equal 36, @line.reload.counted_quantity

    entry(line: @line, code: "CASE-12", source: "scan") # the device matched the code to the line already
    assert_equal 48, @line.reload.counted_quantity

    entry(code: "EACH-1", location: @shop, source: "scan")
    assert_equal 49, @line.reload.counted_quantity
  end

  test "typing packs and loose units sets the count to the total, worked out on the server" do
    result = entry(line: @line, mode: "set", quantity: "999", packs: { @case.id.to_s => "2", "each" => "7" })
    assert_equal 31, @line.reload.counted_quantity, "2 × 12 + 7; the client's quantity is ignored"
    assert_equal({ @case.id.to_s => "2", "each" => "7" }, result.entry.packs)

    other_pack = create_item(@org, name: "Tape").item_packs.create!(organization: @org, name: "Case", quantity: 10)
    assert_raises(ArgumentError) { entry(line: @line, mode: "set", packs: { other_pack.id.to_s => "1" }) }
    assert_raises(ArgumentError) { entry(line: @line, mode: "set", packs: { @case.id.to_s => "-1" }) }
    assert_raises(ArgumentError) { entry(line: @line, mode: "set", packs: { @case.id.to_s => "" }) }
    entry(line: @line, mode: "set", packs: { @case.id.to_s => "0.5" })
    assert_equal 6, @line.reload.counted_quantity, "half a case is 6, a whole number"
  end

  test "a replayed pack entry counts once, and removing a pack makes its barcode count one" do
    uuid = SecureRandom.uuid
    2.times { Counts::RecordEntry.call(count: @count, actor: @owner, client_uuid: uuid, code: "CASE-12", location: @shop, source: "offline") }
    assert_equal 12, @line.reload.counted_quantity

    @case.destroy!
    assert_nil @org.item_barcodes.find_by!(value: "CASE-12").item_pack_id
    entry(code: "CASE-12", location: @shop, source: "scan")
    assert_equal 13, @line.reload.counted_quantity
  end

  test "reorder drafts order whole packs, priced per pack" do
    vendor = @org.vendors.create!(name: "Safety Supply")
    @gloves.update!(vendor:, min_quantity: 50, cost: "0.50")
    @case.update!(for_ordering: true)
    suggestion = Purchasing::ReorderSuggestions.new(@org).call.sole
    assert_equal 20, suggestion.suggested
    line = Purchasing::ReorderSuggestions.new(@org).create_drafts!(actor: @owner, keys: [ suggestion.key ]).sole.lines.sole
    assert_equal [ 2, 12, 6 ], [ line.quantity_ordered, line.units_per_package, line.unit_cost ], "20 ea → 2 cases of 12 at $6.00"
  end
end
