require "test_helper"

# Item catalog behaviour through the real controllers: progressive creation,
# identifiers, duplication, archiving, bulk edit, favorites and custom fields.
class CatalogTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "an item needs only a name; invalid edits re-render with errors" do
    post items_path(org), params: { idempotency_key: SecureRandom.uuid, item: { name: "  Cable   ties " } }
    item = @org.items.find_by!(name: "Cable ties")
    assert_redirected_to item_path(item, **org)
    assert item.number.positive?
    assert_match(/\AI/, item.code)

    patch item_path(item, **org), params: { item: { name: "", cost: "-1" } }
    assert_response :unprocessable_content
    assert_equal "Cable ties", item.reload.name

    patch item_path(item, **org), params: { item: { name: "Cable ties 200mm", cost: "1,250.50", min_quantity: "10", tag_names: "Electrical, consumables" } }
    assert_redirected_to item_path(item, **org)
    item.reload
    assert_equal BigDecimal("1250.50"), item.cost
    assert_equal %w[consumables Electrical].sort, item.tags.map(&:name).sort
  end

  test "SKUs and barcodes are unique per organization, not globally" do
    create_item(@org, name: "Drill", sku: "DR-1")
    duplicate = @org.items.build(name: "Other drill", sku: "dr-1")
    assert_not duplicate.valid?
    assert duplicate.errors.of_kind?(:sku, :taken)

    other_org = create_organization
    assert create_item(other_org, name: "Their drill", sku: "DR-1").persisted?

    first = create_item(@org, name: "Saw")
    first.item_barcodes.create!(organization: @org, value: "036000291452")
    second = create_item(@org, name: "Second saw")
    taken = second.item_barcodes.build(organization: @org, value: "0036000291452") # same GTIN, padded
    assert_not taken.valid?
    their_item = create_item(other_org, name: "Their saw")
    assert their_item.item_barcodes.create!(organization: other_org, value: "036000291452").persisted?
  end

  test "duplicating copies catalog details with fresh identifiers and no stock" do
    item = create_item(@org, name: "Ladder", sku: "LAD-1", cost: 80, tag_names: "Access")
    item.item_barcodes.create!(organization: @org, value: "LADDER-001")
    stock!(item, @shelf, 4)

    post duplicate_item_path(item, **org), params: { copies: 3 }
    copies = @org.items.where("name LIKE ?", "Ladder (copy %)").order(:name).to_a
    assert_equal 3, copies.size
    copies.each do |copy|
      assert_equal 0, copy.quantity_on_hand
      assert_nil copy.sku
      assert_not_equal item.code, copy.code
      assert_empty copy.item_barcodes
      assert_equal [ "Access" ], copy.tags.map(&:name)
      assert_equal BigDecimal("80"), copy.cost
    end
    assert_equal 4, item.reload.quantity_on_hand

    post duplicate_item_path(item, **org), params: { copies: 500 }
    assert_equal 33, @org.items.where("name LIKE ?", "Ladder (copy %)").count, "copies are capped at 30 per request"
  end

  test "archived items leave lists, search and scans, keep history, and can be restored" do
    item = create_item(@org, name: "Old compressor")
    item.item_barcodes.create!(organization: @org, value: "COMP-77")
    stock!(item, @shelf, 1)

    get items_path(**org, q: "compressor")
    assert_response :success
    assert_select "a", text: "Old compressor"

    patch archive_item_path(item, **org)
    assert item.reload.archived?
    get items_path(**org, q: "compressor")
    assert_response :success
    assert_select "a", text: "Old compressor", count: 0
    get archived_items_path(org)
    assert_select "a", text: "Old compressor"
    assert_equal 1, item.stock_movements.count

    delete item_path(item, **org)
    assert @org.items.exists?(item.id), "items with history are never hard-deleted"

    patch restore_item_path(item, **org)
    assert_not item.reload.archived?
    get items_path(**org, q: "compressor")
    assert_select "a", text: "Old compressor"
  end

  test "items without history can be deleted" do
    item = create_item(@org, name: "Typo item")
    delete item_path(item, **org)
    assert_not @org.items.exists?(item.id)
  end

  test "bulk edit applies to this organization's selected items only" do
    category = @org.categories.create!(name: "Power tools")
    a = create_item(@org, name: "Drill A")
    b = create_item(@org, name: "Drill B", tag_names: "Cordless")
    other_org = create_organization
    foreign = create_item(other_org, name: "Foreign drill")

    patch bulk_items_path(org), params: { item_ids: [ a.id, b.id, foreign.id ], category_id: category.id, min_quantity: "3", add_tags: "Makita" }
    [ a, b ].each(&:reload)
    assert_equal [ category.id, category.id ], [ a.category_id, b.category_id ]
    assert_equal [ 3, 3 ], [ a.min_quantity, b.min_quantity ]
    assert_equal [ "Makita" ], a.tags.map(&:name)
    assert_equal %w[Cordless Makita], b.tags.map(&:name)
    assert_nil foreign.reload.category_id

    patch bulk_items_path(org), params: { item_ids: [ a.id, foreign.id ], bulk_action: "archive" }
    assert a.reload.archived?
    assert_not foreign.reload.archived?
  end

  test "bulk edit sets a vendor from the bar, and never another organization's" do
    acme = @org.vendors.create!(name: "Acme Supply")
    foreign = create_organization.vendors.create!(name: "Not ours")
    a, b = create_item(@org, name: "Drill A"), create_item(@org, name: "Drill B")
    get items_path(org)
    assert_select "#bulk-form select[name=vendor_id] option[value=?]", acme.id.to_s, text: "Acme Supply"

    patch bulk_items_path(org), params: { item_ids: [ a.id, b.id ], vendor_id: acme.id }
    assert_equal [ acme.id, acme.id ], [ a.reload.vendor_id, b.reload.vendor_id ]
    patch bulk_items_path(org), params: { item_ids: [ a.id ], vendor_id: foreign.id }
    assert_equal acme.id, a.reload.vendor_id
    assert_match "Couldn't update", flash[:alert]
  end

  test "an archived vendor is listed apart and can be restored, by people who manage purchasing" do
    acme = @org.vendors.create!(name: "Acme Supply")
    delete settings_vendor_path(acme, **org)
    assert acme.reload.archived?
    get settings_vendors_path(org)
    assert_select "summary", text: /Archived vendors \(1\)/
    assert_select "form[action=?]", restore_settings_vendor_path(acme, **org)
    get settings_vendor_path(acme, **org)
    assert_match "Archived", response.body

    viewer = add_member(@org, nil, "viewer").user
    sign_in viewer
    get settings_vendors_path(org)
    assert_select "form[action=?]", restore_settings_vendor_path(acme, **org), count: 0
    patch restore_settings_vendor_path(acme, **org)
    assert acme.reload.archived?

    sign_in @user
    patch restore_settings_vendor_path(acme, **org)
    assert_redirected_to settings_vendor_path(acme, **org)
    assert acme.reload.active?
    assert_equal %w[vendor.archived vendor.restored], AuditEvent.where(auditable: acme).order(:id).pluck(:action)
    get settings_vendors_path(org)
    assert_select "summary", text: /Archived vendors/, count: 0
  end

  test "category tiles stay on screen with the open category marked" do
    tools = @org.categories.create!(name: "Tools")
    drills = @org.categories.create!(name: "Drills", parent: tools)
    @org.categories.create!(name: "Saws", parent: tools)
    @org.categories.create!(name: "Supplies")
    @org.categories.create!(name: "Old stuff").archive!
    create_item(@org, name: "Hammer", category: tools)
    create_item(@org, name: "Cordless drill", category: drills)
    tiles = "nav[aria-label=Categories] a"

    get items_path(**org)
    assert_select "#{tiles}[aria-current=page]", count: 1, text: /All items/
    assert_select tiles, text: /Tools/
    assert_select tiles, text: /Old stuff/, count: 0

    # Inside a top-level category: the same row, that category marked, and
    # the categories inside it below.
    get items_path(**org, category: tools.id)
    assert_select "#{tiles}[aria-current=page]", count: 1, text: /Tools/
    assert_select tiles, text: /All items/
    assert_select tiles, text: /Supplies/
    assert_select "#subcategories-heading", text: "Categories in Tools"
    assert_select "section[aria-labelledby=subcategories-heading] a", text: /Drills/
    assert_select "a", text: "Hammer"
    assert_select "a", text: "Cordless drill", count: 0

    # Inside a category inside another: its siblings, with the way up in the page header.
    get items_path(**org, category: drills.id)
    assert_select "#{tiles}[aria-current=page]", count: 1, text: /Drills/
    assert_select tiles, text: /Saws/
    assert_select tiles, text: /All items|Supplies/, count: 0
    assert_select "#subcategories-heading", count: 0
    assert_select "a[href=?]", items_path(**org, category: tools.id), text: /Tools/

    # Searching hides the row, as before, and looks inside the categories in it too.
    get items_path(**org, category: tools.id, q: "drill")
    assert_select tiles, count: 0
    assert_select "a", text: "Cordless drill"

    # An empty category says so, with a way to add an item to it.
    get items_path(**org, category: @org.categories.find_by!(name: "Saws").id)
    assert_select "h2", text: "This category is empty"
  end

  test "categories: one made inside another, moved, filed on items, and deleted only once empty" do
    get new_category_path(**org)
    assert_select "h1", text: "New category"
    post categories_path(**org), params: { category: { name: "Tools" } }
    tools = @org.categories.find_by!(name: "Tools")
    assert_redirected_to items_path(**org, category: tools.id)
    post categories_path(**org), params: { category: { name: "Drills", parent_id: tools.id } }
    drills = @org.categories.find_by!(name: "Drills")
    assert_equal "Tools › Drills", drills.path_name
    assert_equal "category.created", AuditEvent.where(auditable: drills).sole.action

    get edit_category_path(drills, **org)
    assert_select "select#category_parent_id option", text: "Tools"
    get edit_category_path(tools, **org)
    assert_select "select#category_parent_id option", text: "Tools › Drills", count: 0, message: "not inside itself"

    patch category_path(drills, **org), params: { category: { name: "Drills", parent_id: "" } }
    assert_nil drills.reload.parent_id

    post items_path(**org), params: { idempotency_key: SecureRandom.uuid, item: { name: "Cordless drill", category_id: drills.id } }
    drill = @org.items.find_by!(name: "Cordless drill")
    assert_equal drills, drill.category
    get item_path(drill, **org)
    assert_select "a[href=?]", items_path(**org, category: drills.id), text: "Drills"

    delete category_path(drills, **org)
    assert_match "Move the items and categories out", flash[:alert]
    assert @org.categories.exists?(drills.id)
    drill.update!(category: nil)
    delete category_path(drills, **org)
    assert_not @org.categories.exists?(drills.id)
  end

  test "filters by tag and stock state" do
    tag_item = create_item(@org, name: "Tagged thing", tag_names: "Fragile")
    low = create_item(@org, name: "Low thing", min_quantity: 5)
    stock!(low, @shelf, 2)
    create_item(@org, name: "Plain thing")

    get items_path(**org, tag: tag_item.tags.first.id)
    assert_response :success
    assert_select "a", text: "Tagged thing"
    assert_select "a", text: "Plain thing", count: 0

    get items_path(**org, stock: "low")
    assert_select "a", text: "Low thing"
    assert_select "a", text: "Tagged thing", count: 0
  end

  test "the items table keeps quantities lined up: badge first, unit in its own slot" do
    metres = @org.units.find_or_create_by!(name: "Meter") { it.abbreviation = "m"; it.decimal_places = 2 }
    wire = create_item(@org, name: "Wire", unit: metres, min_quantity: 5)
    stock!(wire, @shelf, BigDecimal("2.5"))

    get items_path(**org, view: "list")
    cell = css_select("table td.num").find { it.text.include?("Low stock") }
    assert_equal "Low stock 2.5 m", cell.text.squish
    assert_equal "m", cell.at_css(".qty-unit").text
  end

  test "favorites are per person" do
    item = create_item(@org, name: "Favorite drill")
    post favorite_item_path(item, **org)
    assert item.favorited_by?(@user)
    follow_redirect!
    assert_select "form#favorite_item_#{item.id}[action='/o/#{@org.slug}/items/#{item.id}/favorite'] input[name=_method][value=delete]"
    create_item(@org, name: "Plain hammer")
    get items_path(starred: "1", **org)
    assert_select "a", text: "Favorite drill"
    assert_select "a", text: "Plain hammer", count: 0
    get search_path(org)
    assert_select "section[aria-label='Your favorites'] a.row-link span", text: "Favorite drill"

    post favorite_item_path(item, **org), as: :turbo_stream
    assert_select "turbo-stream[action=replace][target=favorite_item_#{item.id}] form#favorite_item_#{item.id}"

    other = add_member(@org, nil, "member").user
    assert_not item.favorited_by?(other)
    delete favorite_item_path(item, **org), as: :turbo_stream
    assert_not item.favorited_by?(@user)
    assert_select "turbo-stream form#favorite_item_#{item.id} input[name=_method]", count: 0
  end

  test "custom fields are validated by type and required flag" do
    serial_field = @org.custom_field_definitions.create!(name: "Asset tag", field_type: "text", required: true)
    weight = @org.custom_field_definitions.create!(name: "Weight", field_type: "number")
    color = @org.custom_field_definitions.create!(name: "Color", field_type: "dropdown", options: %w[Red Blue])

    post items_path(org), params: { idempotency_key: SecureRandom.uuid, item: { name: "Helmet", custom_field_values: { weight.key => "heavy" } } }
    assert_response :unprocessable_content
    assert_not @org.items.exists?(name: "Helmet")

    post items_path(org), params: { idempotency_key: SecureRandom.uuid,
                                    item: { name: "Helmet", custom_field_values: { serial_field.key => "AT-9", weight.key => "1.25", color.key => "Red" } } }
    item = @org.items.find_by!(name: "Helmet")
    assert_equal({ serial_field.key => "AT-9", weight.key => "1.25", color.key => "Red" }, item.custom_fields)

    item.custom_field_values = { color.key => "Green" }
    assert_not item.valid?
  end

  test "units fix decimal precision and cannot change once stock has moved" do
    kg = @org.units.create!(name: "Kilogram", abbreviation: "kg", decimal_places: 2)
    each = @org.units.create!(name: "Each", abbreviation: "ea", decimal_places: 0)
    item = create_item(@org, name: "Sand", unit: kg)
    stock!(item, @shelf, BigDecimal("12.75"))
    assert_equal BigDecimal("12.75"), item.reload.quantity_on_hand

    assert_not item.update(unit: each)
    assert item.errors.of_kind?(:unit, :invalid) || item.errors[:unit].any?
  end

  test "photos must be images under the size limit" do
    item = create_item(@org, name: "Camera")
    item.photos.attach(io: StringIO.new("not really a photo"), filename: "notes.txt", content_type: "text/plain")
    assert_not item.valid?
    assert item.errors[:photos].any?

    png = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")
    item = create_item(@org, name: "Camera 2")
    item.photos.attach(io: StringIO.new(png), filename: "pixel.png", content_type: "image/png")
    assert item.valid?, item.errors.full_messages.to_sentence
  end

  test "photos and files upload from the item page" do
    item = create_item(@org, name: "Grinder")

    # Both upload forms must be multipart: Turbo drops files from any other
    # form, which made every upload fail with "Choose a file to upload."
    get item_path(item, **org)
    assert_select "form[enctype='multipart/form-data'] input[type=file][name='files[]']", count: 2

    post item_photos_path(item, **org), params: { kind: "photos" }
    assert_equal "Choose a file to upload.", flash[:alert]

    photo = Rack::Test::UploadedFile.new(Rails.root.join("public/icon.png"), "image/png")
    post item_photos_path(item, **org), params: { kind: "photos", files: [ photo ] }
    assert_redirected_to item_path(item, **org)
    assert_equal "Photo added.", flash[:notice]
    assert_equal 1, item.photos.count

    get file_path(item.reload.photos.first.blob.signed_id, variant: "medium", **org)
    assert_response :success
    assert_equal "image/webp", response.media_type

    not_a_photo = Rack::Test::UploadedFile.new(StringIO.new(+"just text"), "text/plain", original_filename: "notes.txt")
    assert_no_difference("ActiveStorage::Blob.count") do
      post item_photos_path(item, **org), params: { kind: "photos", files: [ not_a_photo ] }
    end
    assert_match(/must be PNG, JPEG/, flash[:alert])
    assert_equal 1, item.photos.count

    sheet = Rack::Test::UploadedFile.new(StringIO.new(+"name,qty\nDisc,4\n"), "text/csv", original_filename: "discs.csv")
    post item_photos_path(item, **org), params: { kind: "attachments", files: [ sheet ] }
    assert_equal "File attached.", flash[:notice]
    assert_equal [ "discs.csv" ], item.attachments.map { it.filename.to_s }
  end

  test "photos and files can be removed, only by people who manage items" do
    item = create_item(@org, name: "Grinder")
    2.times { |i| item.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "grinder-#{i}.png", content_type: "image/png") }
    item.attachments.attach(io: StringIO.new(+"manual"), filename: "manual.txt", content_type: "text/plain")
    first, second = item.photos.attachments.to_a

    get item_path(item, **org)
    assert_select "form[action=?] button[aria-label=?]", item_photo_path(item, first, **org), "Remove photo 1"
    assert_select "form[action=?] button[aria-label=?]", item_photo_path(item, second, **org), "Remove photo 2"
    assert_select "form[action=?] button[aria-label=?]", item_photo_path(item, item.attachments.first, **org), "Remove manual.txt"

    delete item_photo_path(item, second, **org)
    assert_redirected_to item_path(item, **org)
    assert_equal "Photo removed.", flash[:notice]
    assert_equal [ first.id ], item.reload.photos.attachments.map(&:id)

    delete item_photo_path(item, item.attachments.first, **org)
    assert_equal "File removed.", flash[:notice]
    assert_not item.reload.attachments.attached?

    # Another organization's photo can't be reached through this item.
    theirs = create_item(create_organization, name: "Their grinder")
    theirs.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "theirs.png", content_type: "image/png")
    delete item_photo_path(item, theirs.photos.attachments.first, **org)
    assert_response :not_found
    assert theirs.reload.photos.attached?

    # People who can't manage items see no remove button and are refused.
    viewer = add_member(@org, nil, "viewer").user
    sign_in viewer
    get item_path(item, **org)
    assert_select "button[aria-label^=Remove]", count: 0
    delete item_photo_path(item, first, **org)
    assert_response :see_other # form posts redirect back with the reason
    assert_equal "You don't have permission to do that", flash[:alert]
    assert item.reload.photos.attached?
  end

  test "location trees reject cycles and excessive depth" do
    building = create_location(@org, name: "Building")
    room = create_location(@org, name: "Room", parent: building)
    shelf = create_location(@org, name: "Shelf 1", parent: room)
    building.parent = shelf
    assert_not building.valid?

    node = shelf
    (Tree::MAX_DEPTH - 3).times { |i| node = create_location(@org, name: "Level #{i}", parent: node) }
    too_deep = @org.locations.build(name: "Too deep", parent: node)
    assert_not too_deep.valid?

    foreign_parent = create_location(create_organization, name: "Theirs")
    assert_not @org.locations.build(name: "Sneaky", parent: foreign_parent).valid?
  end

  test "grid or list view is remembered per person" do
    create_item(@org, name: "Visible item")
    get items_path(**org, view: "grid")
    assert_response :success
    assert_equal "grid", @user.reload.preferences["items_view"]
    get items_path(org)
    assert_response :success
    assert_equal "grid", @user.reload.preferences["items_view"]
  end
end
