require "test_helper"

# Using a kit in a stores room where every part has its own shelf (Kits::Plan): each line comes from its own place,
# shown with how much is there and changeable, and a line that's short there says so before Save.
class KitPlacesTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org(use_case: "auto_repair")
    @building = create_location(@org, name: "Heavy Diesel Shop")
    @stores = create_location(@org, name: "Stores")
    @shelf_a = create_location(@org, name: "Shelf A", parent: @stores)
    @shelf_b = create_location(@org, name: "Shelf B", parent: @stores)
    @oil_room = create_location(@org, name: "Oil room", parent: @stores)
    litre = @org.units.create!(name: "Litre", abbreviation: "L", decimal_places: 1)
    @oil_filter = create_item(@org, name: "Oil filter")
    @fuel_filter = create_item(@org, name: "Fuel filter")
    @oil = create_item(@org, name: "Engine oil", unit: litre, track_lots: true)
    stock!(@oil_filter, @shelf_a, 6, actor: @owner)
    stock!(@oil_filter, @shelf_b, 1, actor: @owner)
    stock!(@fuel_filter, @shelf_b, 4, actor: @owner)
    @old_lot = @oil.lots.create!(organization: @org, number: "L1", expires_on: 1.month.from_now)
    @new_lot = @oil.lots.create!(organization: @org, number: "L2", expires_on: 1.year.from_now)
    post_stock(@org, @owner, ledger_line(@oil, @oil_room, 10, "initial", lot: @old_lot))
    post_stock(@org, @owner, ledger_line(@oil, @oil_room, 200, "initial", lot: @new_lot))
    @kit = @org.kits.create!(name: "PM 250 h service", lines_attributes: [ { item_id: @oil_filter.id, quantity: 2, position: 0 },
                                                                            { item_id: @fuel_filter.id, quantity: 1, position: 1 },
                                                                            { item_id: @oil.id, quantity: 38, position: 2 } ])
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }
  def line(item) = @kit.lines.find_by!(item:)

  test "each line starts where there's enough of it, most first, says how much is there, and uses it from there" do
    get usage_path(**org, kit_id: @kit.id)
    assert_response :success
    assert_select "select[name='places[#{line(@oil_filter).id}]'] option[selected]", text: "Stores › Shelf A · 6 ea"
    assert_select "select[name='places[#{line(@fuel_filter).id}]'] option[selected]", text: "Stores › Shelf B · 4 ea"
    assert_select "select[name='places[#{line(@oil).id}]'] option[selected]", text: "Stores › Oil room · 210 L"
    assert_select "select[name='places[#{line(@oil_filter).id}]'] optgroup[label='Other places'] option", text: "Heavy Diesel Shop"
    assert_select "select[name=location_id]", count: 0, message: "no one place for the whole kit"
    assert_select "[data-kit-use-target=summary][hidden]"

    post usage_path(org), params: { kit_id: @kit.id, idempotency_key: SecureRandom.uuid, job_reference: "WO 88124",
                                    places: { line(@oil_filter).id => @shelf_a.id, line(@fuel_filter).id => @shelf_b.id, line(@oil).id => @oil_room.id } }
    assert_redirected_to usage_path(org)
    follow_redirect!
    assert_select ".toast [data-toast-message]", text: "Used PM 250 h service on WO 88124."
    assert_equal [ 4, 1, 3 ], [ level(@oil_filter, @shelf_a), level(@oil_filter, @shelf_b), level(@fuel_filter, @shelf_b) ]
    assert_equal [ 10, 162 ], [ level(@oil, @oil_room, lot: @old_lot), level(@oil, @oil_room, lot: @new_lot) ], "the first lot to expire with enough"
  end

  test "the place this person last took it from comes first, if there's enough there" do
    post_stock(@org, @owner, ledger_line(@oil_filter, @shelf_b, 4, "initial"))
    post usage_path(org), params: { item_id: @oil_filter.id, quantity: "1", location_id: @shelf_b.id, idempotency_key: SecureRandom.uuid }
    get usage_path(**org, kit_id: @kit.id)
    assert_select "select[name='places[#{line(@oil_filter).id}]'] option[selected]", text: "Stores › Shelf B · 4 ea"

    post usage_path(org), params: { item_id: @oil_filter.id, quantity: "3", location_id: @shelf_b.id, idempotency_key: SecureRandom.uuid }
    get usage_path(**org, kit_id: @kit.id)
    assert_select "select[name='places[#{line(@oil_filter).id}]'] option[selected]", text: "Stores › Shelf A · 6 ea", message: "only 1 left there"
  end

  test "a line that's short where it's coming from says so before Save, and nothing is used" do
    get usage_path(**org, kit_id: @kit.id, lines: { line(@fuel_filter).id => "9" })
    assert_select "#kit_short_#{line(@fuel_filter).id}:not([hidden])", text: "Only 4 ea there"
    assert_select "#kit_short_#{line(@oil_filter).id}[hidden]"
    assert_select "[data-kit-use-target=summary]:not([hidden])", text: "Not enough Fuel filter where it's coming from. Choose another place or change how much."

    post usage_path(org), params: { kit_id: @kit.id, idempotency_key: SecureRandom.uuid, lines: { line(@fuel_filter).id => "9" },
                                    places: { line(@oil_filter).id => @building.id } }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Oil filter: Not enough Oil filter at Heavy Diesel Shop/
    assert_select "#kit_short_#{line(@oil_filter).id}:not([hidden])", text: "None there"
    assert_select "select[name='places[#{line(@oil_filter).id}]'] option[selected]", text: "Heavy Diesel Shop", message: "the place chosen stays chosen"
    assert_equal [ 6, 4, 210 ], [ level(@oil_filter, @shelf_a), level(@fuel_filter, @shelf_b), @oil.reload.quantity_on_hand ]
  end

  test "a lot-tracked line is short when no one lot has enough" do
    get usage_path(**org, kit_id: @kit.id, lines: { line(@oil).id => "205" })
    assert_select "#kit_short_#{line(@oil).id}:not([hidden])", text: "Only 200 L in one lot there"
  end

  test "0 leaves a line out, nonsense is refused, and an all-zero kit uses nothing" do
    post usage_path(org), params: { kit_id: @kit.id, idempotency_key: SecureRandom.uuid, lines: { line(@oil).id => "0", line(@fuel_filter).id => "" } }
    assert_redirected_to usage_path(org)
    assert_equal [ 4, 3, 210 ], [ level(@oil_filter, @shelf_a), level(@fuel_filter, @shelf_b), @oil.reload.quantity_on_hand ]

    post usage_path(org), params: { kit_id: @kit.id, idempotency_key: SecureRandom.uuid, lines: { line(@oil).id => "lots" } }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: "Engine oil: enter a number like 2 or 2.5, or 0 to leave it out."

    post usage_path(org), params: { kit_id: @kit.id, idempotency_key: SecureRandom.uuid, lines: @kit.lines.to_h { |l| [ l.id, "0" ] } }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: "Nothing to use: every amount is 0."
  end

  test "only places this person can use are offered, and a place they can't use isn't taken from" do
    tech = create_user
    add_member(@org, tech, "member", locations: [ @shelf_b ])
    sign_in tech
    get usage_path(**org, kit_id: @kit.id)
    assert_select "select[name='places[#{line(@oil_filter).id}]']", count: 0, message: "one place: nothing to choose"
    assert_select "input[type=hidden][name='places[#{line(@oil_filter).id}]'][value='#{@shelf_b.id}']"
    assert_select "#kit_short_#{line(@oil_filter).id}:not([hidden])", text: "Only 1 ea there", message: "short where it has to come from"
    post usage_path(org), params: { kit_id: @kit.id, idempotency_key: SecureRandom.uuid, places: { line(@oil_filter).id => @shelf_a.id } }
    assert_response :unprocessable_content
    assert_equal 6, level(@oil_filter, @shelf_a)
  end
end
