require "test_helper"

# What a device keeps to work with no connection (ADR-048).
class OfflineCatalogTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @store = create_location(@org, name: "Store")
    @freezer = create_location(@org, name: "Walk-in freezer", parent: @store)
    @other = create_location(@org, name: "Other store")
    @milk = create_item(@org, name: "Milk")
    @cups = create_item(@org, name: "Cups")
    @lids = create_item(@org, name: "Lids")
    stock!(@milk, @freezer, 12, actor: @owner)
    stock!(@cups, @other, 50, actor: @owner)
  end

  # Every page until it's caught up, as lib/offline_store.js asks for them.
  def sync(membership = @owner, cursor: nil, **options)
    pages = []
    loop do
      page = Offline::Catalog.call(membership:, cursor:, **options)
      pages << page
      cursor = page[:cursor]
      break unless page[:more]
    end
    { pages:, cursor:, items: pages.flat_map { |p| p[:items] }.uniq { |i| i[:id] }, levels: pages.flat_map { |p| p[:levels] },
      locations: pages.flat_map { |p| p[:locations] }, tombstones: pages.flat_map { |p| p[:tombstones] } }
  end

  test "a small business: every item, place, category and level, a page at a time, then only what changed" do
    first = sync(page: 2)
    assert first[:pages].size > 1, "pages of two"
    assert first[:pages].first[:reset], "the first sync starts the device from nothing"
    assert_equal %w[Cups Lids Milk], first[:items].map { |i| i[:name] }.sort
    assert_equal [ [ @milk.id, @freezer.id, "12" ], [ @cups.id, @other.id, "50" ] ].sort, first[:levels].map { |l| l.values_at(:item_id, :location_id, :quantity) }.sort
    freezer = first[:locations].find { |l| l[:id] == @freezer.id }
    assert_equal [ "Walk-in freezer", [ @store.id ] ], freezer.values_at(:name, :ancestor_ids)

    @lids.update!(name: "Lids (12 oz)")
    @cups.item_barcodes.create!(organization: @org, value: "CUP-12")
    stock!(@milk, @freezer, -2, actor: @owner)
    changed = sync(cursor: first[:cursor])
    assert_not changed[:pages].first[:reset]
    assert_includes changed[:items].map { |i| i[:name] }, "Lids (12 oz)"
    assert_equal [ "CUP-12" ], changed[:items].find { |i| i[:name] == "Cups" }[:barcodes], "a new barcode counts as a change to the item"
    assert_includes changed[:levels].map { |l| [ l[:item_id], l[:quantity] ] }, [ @milk.id, "10" ]

    @lids.archive!
    assert_includes sync(cursor: changed[:cursor])[:tombstones], { type: "Item", id: @lids.id }
  end

  test "once caught up, nothing comes again but what changed" do
    [ Item, StockLevel, Location ].each { |model| model.where(organization_id: @org.id).update_all(updated_at: 1.hour.ago) }
    first = sync
    quiet = sync(cursor: first[:cursor])
    assert_equal [ [], [], [] ], [ quiet[:items], quiet[:levels], quiet[:locations] ]
    @milk.update!(name: "Oat milk")
    assert_equal [ "Oat milk" ], sync(cursor: quiet[:cursor])[:items].map { |i| i[:name] }
  end

  test "places' minimums, for restocking offline, and a removed one is forgotten" do
    minimum = @org.reorder_levels.create!(item: @milk, location: @freezer, min_quantity: 20, reorder_quantity: 24)
    first = sync
    assert_equal [ [ @milk.id, @freezer.id, "20", "24" ] ], first[:pages].flat_map { |p| p[:minimums] }.map { |m| m.values_at(:item_id, :location_id, :min_quantity, :reorder_quantity) }
    minimum.destroy!
    assert_includes sync(cursor: first[:cursor])[:tombstones], { type: "ReorderLevel", id: minimum.id }
  end

  test "rows sharing a timestamp across a page boundary all arrive" do
    Item.where(id: [ @milk.id, @cups.id, @lids.id ]).update_all(updated_at: Time.current.change(usec: 0))
    assert_equal 3, sync(page: 1)[:items].size
  end

  test "a big business: someone limited to one store keeps its items and places, and an item stocked there later arrives with it" do
    crew = add_member(@org, create_user, "member")
    crew.membership_locations.create!(organization: @org, location: @store)
    crew.reset_permission_cache!

    first = sync(crew, small: 2)
    assert_equal "stocked:#{@store.id}", first[:pages].first[:scope]
    assert_equal [ "Milk" ], first[:items].map { |i| i[:name] }, "only what's stocked at their store (the freezer is in it)"
    assert_equal [ @store.id, @freezer.id ].sort, first[:locations].map { |l| l[:id] }.sort
    assert_equal [ @freezer.id ], first[:levels].map { |l| l[:location_id] }

    stock!(@lids, @freezer, 6, actor: @owner)
    later = sync(crew, cursor: first[:cursor], small: 2)
    assert_includes later[:items].map { |i| i[:name] }, "Lids", "its first stock here brings the item"
    assert_includes later[:levels].map { |l| [ l[:item_id], l[:quantity] ] }, [ @lids.id, "6" ]
    assert_not_includes later[:items].map { |i| i[:name] }, "Cups", "stocked only at the other store"
  end

  test "when what someone keeps changes, the device starts again" do
    first = sync
    assert_equal "all", first[:pages].first[:scope]
    again = sync(cursor: first[:cursor], small: 2)
    assert again[:pages].first[:reset], "the business grew past the size everyone keeps whole"
    assert_equal [ "Cups", "Milk" ], again[:items].map { |i| i[:name] }.sort, "everything again, for the new scope"
  end
end
