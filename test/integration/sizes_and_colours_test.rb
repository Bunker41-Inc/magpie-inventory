require "test_helper"

# Sizes and colours (ADR-034): a product's variants, each an ordinary item,
# made in one go, shown and stocked as a grid, extended later, and imported
# from a Shopify-style product export.
class SizesAndColoursTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org(use_case: "apparel")
    @store = create_location(@org, name: "Queen St", kind: "store")
    @other = create_location(@org, name: "King St", kind: "store")
    @tops = @org.categories.create!(name: "Tops")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def make_tee
    post item_groups_path(org), params: { name: "Classic tee", sku_base: "TEE", option_1_name: "Size", option_1_values: "S, M, L",
                                          option_2_name: "Colour", option_2_values: "Black, White", category_id: @tops.id, price: "25", min_quantity: "2" }
    @org.item_groups.find_by!(name: "Classic tee")
  end

  test "one item per size and colour, with its own SKU and the shared details" do
    group = make_tee
    assert_redirected_to item_group_path(group, **org, stock: 1)
    items = group.items
    assert_equal 6, items.size
    tee = items.find { |i| i.variant_options == { "Size" => "M", "Colour" => "Black" } }
    assert_equal [ "Classic tee – M / Black", "TEE-M-BLACK", @tops.id, 25, 2 ], [ tee.name, tee.sku, tee.category_id, tee.price.to_i, tee.min_quantity.to_i ]
    assert_equal "M / Black", tee.variant_label
  end

  test "the grid takes starting stock at a place and shows it by size and colour" do
    group = make_tee
    small_black = group.items.find { |i| i.variant_options == { "Size" => "S", "Colour" => "Black" } }
    large_white = group.items.find { |i| i.variant_options == { "Size" => "L", "Colour" => "White" } }
    get item_group_path(group, **org, stock: 1, location_id: @store.id)
    assert_select "input[name='quantities[#{small_black.id}]']"

    patch stock_item_group_path(group, **org), params: { location_id: @store.id, idempotency_key: SecureRandom.uuid,
                                                         quantities: { small_black.id => "4", large_white.id => "7" } }
    follow_redirect!
    assert_match "2 numbers saved at Queen St.", response.body
    assert_equal [ 4, 7 ], [ level(small_black, @store), level(large_white, @store) ]
    assert_select "thead th", text: "Black"
    assert_select "tbody th", text: "S"
    assert_select "tfoot td.num", text: "11"

    get item_group_path(group, **org, location_id: @other.id)
    assert_select "tfoot td.num", text: "0", minimum: 1
  end

  test "a new size makes one item per colour, copying the details" do
    group = make_tee
    post values_item_group_path(group, **org), params: { option: "Size", values: "XL, m" }
    follow_redirect!
    assert_match "Added 2 items.", response.body
    xl = group.reload.items.select { |i| i.variant_options["Size"] == "XL" }
    assert_equal [ "Classic tee – XL / Black", "Classic tee – XL / White" ], xl.map(&:name).sort
    assert_equal [ "TEE-XL-BLACK", "TEE-XL-WHITE" ], xl.map(&:sku).sort
    assert_equal [ @tops.id ], xl.map(&:category_id).uniq
  end

  test "the item page lists its sizes and colours, and renaming the product renames them" do
    group = make_tee
    tee = group.items.first
    get item_path(tee, **org)
    assert_select "section[aria-labelledby=variants] .flex-wrap a", 6
    assert_select "section[aria-labelledby=variants] a[aria-current=page]", text: /S \/ Black/

    patch item_group_path(group, **org), params: { item_group: { name: "Everyday tee" } }
    assert_equal "Everyday tee – S / Black", tee.reload.name
  end

  test "too many combinations, or options without values, are refused" do
    post item_groups_path(org), params: { name: "Socks", option_1_name: "Size", option_1_values: (1..30).map(&:to_s).join(","),
                                          option_2_name: "Colour", option_2_values: (1..10).map { |i| "C#{i}" }.join(",") }
    assert_response :unprocessable_content
    assert_match "That makes 300 items", response.body
    post item_groups_path(org), params: { name: "Socks", option_1_name: "Size", option_1_values: "" }
    assert_response :unprocessable_content
    assert_nil @org.item_groups.find_by(name: "Socks")
  end

  test "a Shopify product export: handles group the variants, later rows leave the title out, image rows are skipped" do
    csv = <<~CSV
      Handle,Title,Vendor,Option1 Name,Option1 Value,Option2 Name,Option2 Value,Variant SKU,Variant Inventory Qty,Variant Price,Variant Barcode,Image Src
      runner,Trail runner,Stride,Size,8,Colour,Grey,RUN-8-GRY,3,120.00,0001,https://example.com/a.jpg
      runner,,,,9,,Grey,RUN-9-GRY,5,120.00,0002,
      runner,,,,,,,,,,,https://example.com/b.jpg
      cap,Wool cap,Stride,Title,Default Title,,,CAP-1,10,30.00,0003,
    CSV
    post imports_path(org), params: { file: Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: "products_export.csv") }
    import = @org.imports.last
    assert_equal "variant_group", import.mapping["0"]
    patch import_path(import, **org), params: { mapping: import.mapping, match_by: "sku", default_location_id: @store.id }
    perform_enqueued_jobs { post start_import_path(import, **org) }

    group = @org.item_groups.find_by!(name: "Trail runner")
    assert_equal %w[Size Colour], group.option_names
    assert_equal [ "Trail runner – 8 / Grey", "Trail runner – 9 / Grey" ], group.items.map(&:name).sort
    assert_equal 5, level(@org.items.find_by!(sku: "RUN-9-GRY"), @store)
    cap = @org.items.find_by!(sku: "CAP-1")
    assert_equal [ "Wool cap", nil ], [ cap.name, cap.item_group_id ]
    assert_nil @org.items.find_by(name: "Trail runner"), "no stray item from the image row"
  end

  test "Size and Colour columns work too" do
    csv = "Name,Size,Colour,SKU,Quantity\nRain jacket,M,Navy,RJ-M-N,2\nRain jacket,L,Navy,RJ-L-N,1\n"
    post imports_path(org), params: { file: Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: "jackets.csv") }
    import = @org.imports.last
    patch import_path(import, **org), params: { mapping: import.mapping, match_by: "sku", default_location_id: @store.id }
    perform_enqueued_jobs { post start_import_path(import, **org) }
    group = @org.item_groups.find_by!(name: "Rain jacket")
    assert_equal({ "Size" => "L", "Colour" => "Navy" }, @org.items.find_by!(sku: "RJ-L-N").variant_options)
    assert_equal 2, group.items.size
  end
end
