require "test_helper"

class LabelsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
    @item = create_item(@org, name: "Ladder")
    @loc = create_location(@org, name: "Bay 1")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "prints item and location labels as PDF" do
    get new_labels_path(org.merge(item_ids: [ @item.id ], location_ids: [ @loc.id ]))
    assert_response :success
    post labels_path(org), params: { item_ids: [ @item.id ], location_ids: [ @loc.id ], symbology: "code128", template: "avery_5160", copies: "each", copies_each: "2" }
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF")
  end

  test "the next print starts on the label size used last" do
    post labels_path(org), params: { item_ids: [ @item.id ], symbology: "qr", template: "thermal_2x1", copies: "each", copies_each: "1" }
    assert_equal "thermal_2x1", @user.reload.preferences["label_template"]
    get new_labels_path(org.merge(item_ids: [ @item.id ]))
    assert_select "select[name=template] option[selected][value=thermal_2x1]"
  end

  test "labelling items needs the item permission, and labelling places the location one" do
    viewer = add_member(@org, nil, "viewer").user
    sign_in viewer
    get new_labels_path(org.merge(item_ids: [ @item.id ]))
    assert_response :forbidden
    post labels_path(org), params: { location_ids: [ @loc.id ], symbology: "qr", template: "thermal_2x1" }
    assert_response :redirect
    assert_match "permission", flash[:alert]
    get item_path(@item, **org)
    assert_select "a", text: "Print label", count: 0
    get location_path(@loc, **org)
    assert_select "a[href*='labels/new']", count: 0

    member = add_member(@org, nil, "member").user # can manage items, not places
    sign_in member
    get new_labels_path(org.merge(item_ids: [ @item.id ]))
    assert_response :success
    get new_labels_path(org.merge(location_ids: [ @loc.id ]))
    assert_response :forbidden
  end

  test "items from another organization are silently excluded" do
    other_org, = setup_org
    foreign = create_item(other_org)
    post labels_path(org), params: { item_ids: [ foreign.id ], symbology: "qr", template: "thermal_2x1" }
    assert_response :redirect
  end

  test "for a Bluetooth label printer, each label comes as data to draw at the printer's resolution (ADR-063)" do
    post labels_path(org), params: { item_ids: [ @item.id ], symbology: "qr", template: "thermal_40x30", copies: "each", copies_each: "2" }, as: :json
    assert_response :success
    drawing = response.parsed_body
    assert_equal [ 40.0, 30.0, "qr" ], drawing.values_at("width_mm", "height_mm", "symbology")
    assert_equal 2, drawing["labels"].size
    label = drawing["labels"].first
    assert_equal @item.name, label["title"]
    assert_includes label["details"], @item.code
    assert label["qr"].all? { |row| row.match?(/\A[01]+\z/) && row.size == label["qr"].size }, "a square of dark and light modules"
    assert_equal Barcodes::Qr.matrix("http://www.example.com/s/#{@item.code}").size, label["qr"].size

    post labels_path(org), params: { item_ids: [ @item.id ], symbology: "code128", template: "thermal_50x30" }, as: :json
    label = response.parsed_body["labels"].first
    assert_equal Barcodes::Code128.bars(@item.code), label["bars"]
    assert_equal Barcodes::Code128.module_count(@item.code), label["modules"]
    assert AuditEvent.where(action: "labels.printed").last.data["to"] == "bluetooth"
  end
end
