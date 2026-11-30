require "test_helper"

# Counting before the catalog exists: unknown codes keep their counts, and
# naming them later counts what was scanned (Counts::FoundCodes).
class FoundCodesTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @van = create_location(@org, name: "Van")
    @counter = add_member(@org, nil, "member")
  end

  def start_count(**attrs)
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", **attrs)
    assert form.save, form.errors.full_messages.to_sentence
    form.count
  end

  def scan(count, code, quantity: 1, location: @shelf, actor: @owner)
    Counts::RecordEntry.call(count:, actor:, client_uuid: SecureRandom.uuid, code:, quantity:, location:, source: "scan")
  end

  def found = Counts::FoundCodes

  test "a first stocktake with an empty catalog: naming a code creates the item and counts every scan of it" do
    count = start_count
    assert_equal 0, count.lines_count
    assert_equal :unknown, scan(count, "NEW-1", quantity: 3).status
    scan(count, "NEW-1", quantity: 2, location: @van, actor: @counter)
    scan(count, "NEW-2")
    assert_equal [ "NEW-1", "NEW-2" ], found.groups(count).map(&:value)
    assert_equal 5, found.groups(count).first.quantity

    item = found.create_item!(count:, actor: @owner, value: "NEW-1", name: "Hinges")
    assert_equal "Hinges", item.name
    assert_equal [ "NEW-1" ], item.item_barcodes.pluck(:value)
    shelf_line = count.lines.find_by!(item:, location: @shelf)
    van_line = count.lines.find_by!(item:, location: @van)
    assert_equal [ 0, 3, "adjust" ], [ shelf_line.expected_quantity, shelf_line.counted_quantity, shelf_line.resolution ]
    assert_equal 2, van_line.counted_quantity
    assert_equal @counter.user_id, van_line.entries.sole.user_id, "credited to the person who scanned"
    assert_equal [ "NEW-2" ], found.groups(count).map(&:value)

    assert scan(count, "NEW-1").ok?, "once named, the code counts like any other"
    assert_equal 4, shelf_line.reload.counted_quantity

    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Complete.call(count: count.reload, actor: @owner)
    assert_equal 4, level(item, @shelf)
    assert_equal 2, level(item, @van)
    assert_equal 6, item.reload.quantity_on_hand
  end

  test "linking a code to an existing item counts its scans against what the books expected" do
    bolts = create_item(@org, name: "Bolts")
    stock!(bolts, @shelf, 10, actor: @owner)
    count = start_count
    scan(count, "OLD-UPC", quantity: 4)

    found.link!(count:, actor: @owner, value: "OLD-UPC", item: bolts)
    line = count.lines.find_by!(item: bolts, location: @shelf)
    assert_equal [ 10, 4, nil ], [ line.expected_quantity, line.counted_quantity, line.resolution ],
                 "a real difference is left for the reviewer to decide"
    assert bolts.item_barcodes.exists?(value: "OLD-UPC")
    assert_equal "linked", count.unknown_scans.sole.status
  end

  test "codes scanned without choosing a place need one, and each code is handled once" do
    count = start_count
    scan(count, "LOOSE", quantity: 2, location: nil)
    assert found.groups(count).sole.needs_location?

    error = assert_raises(Counts::Error) { found.create_item!(count:, actor: @owner, value: "LOOSE", name: "Washers") }
    assert_match "Choose where LOOSE was found", error.message
    assert_not @org.items.exists?(name: "Washers"), "nothing is half-created"

    item = found.create_item!(count:, actor: @owner, value: "LOOSE", name: "Washers", location: @van)
    assert_equal 2, count.lines.find_by!(item:, location: @van).counted_quantity
    assert_raises(Counts::Conflict) { found.create_item!(count:, actor: @owner, value: "LOOSE", name: "Again", location: @van) }
    assert_equal 1, count.lines.where(item:).count
  end

  test "found codes can be named during review, then completion posts them" do
    count = start_count
    scan(count, "LATE", quantity: 7)
    Counts::Workflow.submit!(count:, actor: @owner)

    item = found.create_item!(count: count.reload, actor: @owner, value: "LATE", name: "Tape")
    Counts::Complete.call(count: count.reload, actor: @owner)
    assert_equal 7, level(item, @shelf)
  end

  test "who can name codes, and what can't be linked" do
    count = start_count
    scan(count, "X1")
    counting_only = @org.roles.create!(name: "Counter", permissions: %w[counts.perform])
    temp = @org.memberships.create!(user: create_user, role: counting_only)
    assert_raises(Authorization::NotAuthorized) { found.create_item!(count:, actor: temp, value: "X1", name: "Nope") }

    drill = create_item(@org, name: "Drill", item_type: "equipment", serialized: true)
    flour = create_item(@org, name: "Flour", track_lots: true)
    assert_match "serial number", assert_raises(Counts::Error) { found.link!(count:, actor: @owner, value: "X1", item: drill) }.message
    assert_match "lot", assert_raises(Counts::Error) { found.link!(count:, actor: @owner, value: "X1", item: flour) }.message

    assert_equal 1, found.dismiss!(count:, actor: @owner, value: "X1")
    assert_equal "dismissed", count.unknown_scans.sole.status
    assert_equal 0, count.lines.count

    scan(count, "X2")
    Counts::Workflow.void!(count:, actor: @owner, reason: "Wrong day")
    assert_raises(Counts::Conflict) { found.create_item!(count: count.reload, actor: @owner, value: "X2", name: "Late") }
  end
end
