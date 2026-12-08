require "test_helper"

# Adding and editing items with no connection (ADR-050): sent as operations, applied once, an added item usable by
# what follows it, and a field someone else changed meanwhile left as they made it and reported as a clash.
class OfflineItemEditsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van")
    @dairy = @org.categories.create!(name: "Dairy")
    @milk = create_item(@org, name: "Oat milk", sku: "OAT-1", min_quantity: 4)
    sign_in @user
  end

  def send_changes(*mutations)
    post "/o/#{@org.slug}/offline/mutations", params: { mutations: }, as: :json
    assert_response :success
    response.parsed_body["results"]
  end

  test "an item added offline, with barcodes and starting stock, can be moved before it reaches the server" do
    add = { id: SecureRandom.uuid, type: "item.create",
            payload: { name: "Cold brew", sku: "CB-1", category_id: @dairy.id, unit_id: @org.units.create!(name: "Liter", abbreviation: "L", decimal_places: 2).id,
                       min_quantity: "2", barcodes: [ "CB-001", "CB-002" ], initial_quantity: "10", location_id: @shop.id } }
    move = { id: SecureRandom.uuid, type: "transfer.create", payload: { item_id: "new:#{add[:id]}", from_location_id: @shop.id, to_location_id: @van.id, quantity: "3" } }

    results = send_changes(add, move)
    assert_equal %w[applied applied], results.map { |r| r["status"] }
    item = @org.items.find(results.first.dig("data", "item_id"))
    assert_equal [ "Cold brew", "CB-1", @dairy, "L", 2 ], [ item.name, item.sku, item.category, item.unit_label, item.min_quantity ]
    assert_equal %w[CB-001 CB-002], item.item_barcodes.order(:id).pluck(:value)
    assert_equal [ 7, 3 ], [ @shop, @van ].map { |l| StockLevel.where(item:, location: l).sum(:quantity).to_i }

    assert send_changes(add).sole["replayed"]
    assert_equal 1, @org.items.where(name: "Cold brew").count, "added once"
  end

  test "an edit changes what nobody else touched, and leaves a field someone changed meanwhile, saying so" do
    @milk.update!(name: "Oat milk (1 L)") # someone else, while the device still had "Oat milk"
    @milk.item_barcodes.create!(organization: @org, value: "OAT-OLD")
    edit = { id: SecureRandom.uuid, type: "item.update",
             payload: { item_id: @milk.id, changes: { name: "Oat milk 1L", category_id: @dairy.id, min_quantity: "6" },
                        base: { name: "Oat milk", category_id: nil, min_quantity: "4" }, barcodes_added: [ "OAT-NEW" ], barcodes_removed: [ "OAT-OLD" ] } }

    result = send_changes(edit).sole
    assert_equal "applied", result["status"]
    @milk.reload
    assert_equal [ "Oat milk (1 L)", @dairy, 6 ], [ @milk.name, @milk.category, @milk.min_quantity ]
    assert_equal [ "OAT-NEW" ], @milk.item_barcodes.pluck(:value)
    assert_equal [ { "field" => "name", "label" => "Name", "yours" => "Oat milk 1L", "theirs" => "Oat milk (1 L)" } ], result.dig("data", "clashes")
    assert_match "Name (you entered “Oat milk 1L”, it's “Oat milk (1 L)”)", result.dig("data", "message")
    assert_equal %w[category_id min_quantity], result.dig("data", "applied").sort
  end

  test "a change matching what someone else already made isn't a clash, and a barcode already on another item is" do
    @milk.update!(name: "Oat milk 1L")
    other = create_item(@org, name: "Almond milk")
    other.item_barcodes.create!(organization: @org, value: "TAKEN")
    result = send_changes({ id: SecureRandom.uuid, type: "item.update",
                            payload: { item_id: @milk.id, changes: { name: "Oat milk 1L" }, base: { name: "Oat milk" }, barcodes_added: [ "TAKEN" ] } }).sole
    assert_equal [ "barcode" ], result.dig("data", "clashes").map { |c| c["field"] }
    assert_match "already linked to another item", result.dig("data", "message")
  end

  test "someone who can't manage items can't add or edit them offline" do
    viewer = create_user
    add_member(@org, viewer, "viewer")
    sign_in viewer
    results = send_changes({ id: SecureRandom.uuid, type: "item.create", payload: { name: "Nope" } },
                           { id: SecureRandom.uuid, type: "item.update", payload: { item_id: @milk.id, changes: { name: "Nope" } } })
    assert_equal [ %w[rejected forbidden] ] * 2, results.map { |r| r.values_at("status", "code") }
    assert_equal "Oat milk", @milk.reload.name
  end
end
