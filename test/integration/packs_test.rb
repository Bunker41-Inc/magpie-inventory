require "test_helper"

# Counting in packs (ADR-026) through the item page, the counting screen, the
# snapshot used offline, the API and sync, and purchase orders.
class PacksTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[purchasing])
    @shop = create_location(@org, name: "Shop")
    @gloves = create_item(@org, name: "Gloves")
    stock!(@gloves, @shop, 30, actor: @owner)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "add packs, choose the one for orders, put a barcode on a pack, remove a pack" do
    get item_path(@gloves, **org)
    assert_select "#packs h2", "Packs"
    post item_packs_path(@gloves, **org), params: { name: " Case ", quantity: "12", for_ordering: "1" }
    pack = @gloves.item_packs.sole
    assert_equal [ "Case", 12, true ], [ pack.name, pack.quantity, pack.for_ordering? ]
    post item_packs_path(@gloves, **org), params: { name: "Single", quantity: "1" }
    assert_match "not 1", flash[:alert]

    post item_barcodes_path(@gloves, **org), params: { value: "CASE-12", item_pack_id: pack.id }
    assert_equal pack, @gloves.item_barcodes.sole.item_pack
    get item_path(@gloves, **org)
    assert_select "#packs li", text: /Case.*12 ea.*For orders/m
    assert_select "li", text: /CASE-12.*Case/m
    assert_select "select[name=item_pack_id][form=item_barcode_form] option", text: "Case (12 ea)"

    patch item_pack_path(@gloves, pack, **org), params: { for_ordering: "0" }
    assert_not pack.reload.for_ordering?
    delete item_pack_path(@gloves, pack, **org)
    assert_empty @gloves.item_packs
    assert_nil @gloves.item_barcodes.sole.item_pack_id
    assert_equal %w[item.pack_added item.barcode_added item.pack_updated item.pack_removed], @org.audit_events.where(auditable: @gloves).order(:id).pluck(:action).last(4)
  end

  test "viewers can't change packs; nor can anyone on an archived item" do
    viewer = add_member(@org, nil, "viewer")
    sign_in viewer.user
    get item_path(@gloves, **org)
    assert_select "#packs", count: 0
    post item_packs_path(@gloves, **org), params: { name: "Case", quantity: "12" }
    assert_empty @gloves.item_packs

    sign_in @user
    @gloves.update!(archived_at: Time.current)
    post item_packs_path(@gloves, **org), params: { name: "Case", quantity: "12" }
    assert_empty @gloves.item_packs
  end

  test "the counting screen counts in packs and says what a pack scan added" do
    pack = @gloves.item_packs.create!(organization: @org, name: "Case", quantity: 12)
    @gloves.item_barcodes.create!(organization: @org, value: "CASE-12", item_pack: pack)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    line = count.lines.find_by!(item: @gloves)

    get stock_count_path(count, **org)
    assert_select "##{ActionView::RecordIdentifier.dom_id(line)} details summary", "Count in packs"
    assert_select "input[data-pack-id=?][data-pack-quantity=?]", pack.id.to_s, "12"
    assert_select "input[data-pack-id=each][aria-label=?]", "Loose (ea), Gloves at Shop"

    post stock_count_entries_path(count, format: :json, **org), params: { client_uuid: "p1", line_id: line.id, mode: "set", quantity: "0", packs: { pack.id.to_s => "40", "each" => "7" } }, as: :json
    assert_equal [ "487", "40 cases + 7 loose" ], response.parsed_body.values_at("line", "packs").then { |l, p| [ l["counted_quantity"], p ] }

    post stock_count_entries_path(count, format: :json, **org), params: { client_uuid: "p2", code: "CASE-12", location_id: @shop.id }, as: :json
    assert_equal [ "499", "1 case" ], response.parsed_body.values_at("line", "packs").then { |l, p| [ l["counted_quantity"], p ] }

    get snapshot_stock_count_path(count, format: :json, **org)
    snapshot_line = response.parsed_body["lines"].find { |l| l["id"] == line.id }
    assert_equal [ { "id" => pack.id, "name" => "Case", "quantity" => "12", "for_ordering" => false, "barcodes" => [ "CASE-12" ], "label" => "Case (12 ea)" } ],
                 snapshot_line["packs"]
  end

  test "API and offline sync count in packs too; items list their packs" do
    pack = @gloves.item_packs.create!(organization: @org, name: "Case", quantity: 12)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    line = count.lines.find_by!(item: @gloves)
    token = ApiToken.issue!(organization: @org, user: @user, name: "Test", scopes: %w[read counts sync])
    headers = { "Authorization" => "Bearer #{token.token}", "Accept" => "application/json" }

    get "/api/v1/items/#{@gloves.id}", headers: headers
    assert_equal [ "Case" ], response.parsed_body.dig("data", "packs").map { |p| p["name"] }

    post "/api/v1/stock_counts/#{count.id}/entries", params: { client_uuid: "a1", line_id: line.id, mode: "set", packs: { pack.id.to_s => "2" } }, headers:, as: :json
    assert_equal "24", response.parsed_body.dig("line", "counted_quantity")

    mutation = { id: "m1", type: "count_entry.create", payload: { count_id: count.id, line_id: line.id, mode: "set", packs: { pack.id.to_s => "3", "each" => "1" } } }
    post "/api/v1/sync/mutations", params: { mutations: [ mutation ], sent_at: Time.current.iso8601 }, headers:, as: :json
    assert_equal %w[applied 37], response.parsed_body.dig("results", 0).then { |r| [ r["status"], r.dig("data", "counted_quantity") ] }
  end

  test "purchase order lines know each item's ordering pack" do
    @gloves.item_packs.create!(organization: @org, name: "Case", quantity: 12, for_ordering: true)
    create_item(@org, name: "Tape")
    get new_purchase_order_path(org)
    assert_select "template input[role=combobox][aria-label=Item]"
    # The line's item picker gets each item's ordering pack from the search.
    get search_path(**org, q: "Gloves", format: :json)
    assert_equal [ [ @gloves.id, "12" ] ], response.parsed_body["items"].map { |i| [ i["id"], i["pack"] ] }
    get search_path(**org, q: "Tape", format: :json)
    assert_nil response.parsed_body["items"].sole["pack"]
  end
end
