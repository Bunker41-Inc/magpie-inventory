require "test_helper"

# Everyday stock work (ADR-075): place pickers that know where the item is and where this person works, today's job
# reference from the ledger, Move going on to the next item, the café crew's delivery form, throwing out a whole
# expired lot, and finding a check-out without a camera.
class EverydayStockWorkTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org(use_case: "trades")
    @org.update!(features: @org.features | %w[checkouts lots purchasing])
    @stores = create_location(@org, name: "Stores")
    @aisle = create_location(@org, name: "Aisle 01", parent: @stores)
    @shelf_a = create_location(@org, name: "Shelf A", parent: @aisle)
    @shelf_b = create_location(@org, name: "Shelf B", parent: @aisle)
    @van = create_location(@org, name: "Van 2")
    @tape = create_item(@org, name: "Tape")
    @glue = create_item(@org, name: "Glue")
    @clerk = add_member(@org, nil, "owner") # stock put in by someone else, so it isn't this person's habit
    stock!(@tape, @shelf_a, 36, actor: @clerk)
    stock!(@tape, @van, 4, actor: @clerk)
    stock!(@glue, @shelf_b, 10, actor: @clerk)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def use!(item, place, quantity, **params)
    post usage_path(org), params: { item_id: item.id, location_id: place.id, quantity: quantity.to_s, idempotency_key: SecureRandom.uuid, **params }
    assert_response :see_other
  end

  def options(group) = css_select("select#location_id optgroup[label='#{group}'] option").map(&:text)
  def chosen(select) = css_select("select##{select} option[selected]").map(&:text)

  # ---- place pickers ---------------------------------------------------------------------

  test "Use lists where the item is first, with how much, then your recent places, then the rest as a tree" do
    use!(@glue, @shelf_b, 1)
    get usage_path(**org, item_id: @tape.id)
    assert_equal [ "Stores › Aisle 01 › Shelf A · 36 ea", "Van 2 · 4 ea" ], options("Where it is")
    assert_equal [ "Stores › Aisle 01 › Shelf B" ], options("Your recent places")
    assert_equal [ "Stores", "Stores › Aisle 01" ], options("Other places")
    assert_select "select#location_id option[value='#{@shelf_a.id}'][data-available='36']"
    assert_equal [ "Stores › Aisle 01 › Shelf A · 36 ea" ], chosen("location_id"), "where most of it is"
    assert_select "p#use-quantity-short[data-place-stock-target=message][hidden]"
  end

  test "taking an item starts where you last took it from, while there's some there" do
    use!(@tape, @van, 1)
    get usage_path(**org, item_id: @tape.id)
    assert_equal [ "Van 2 · 3 ea" ], chosen("location_id")
    get waste_path(**org, item_id: @tape.id)
    assert_equal [ "Van 2 · 3 ea" ], chosen("location_id")

    use!(@tape, @van, 3)
    get usage_path(**org, item_id: @tape.id)
    assert_equal [ "Stores › Aisle 01 › Shelf A · 36 ea" ], chosen("location_id"), "none left in the van"
  end

  test "someone else's habits don't move your defaults" do
    other = add_member(@org, nil, "owner")
    sign_in other.user
    use!(@tape, @van, 1)
    sign_in @user
    get usage_path(**org, item_id: @tape.id)
    assert_equal [ "Stores › Aisle 01 › Shelf A · 36 ea" ], chosen("location_id")
    assert_empty options("Your recent places")
  end

  # ---- the job reference -----------------------------------------------------------------

  test "today's job reference is offered on any device, to the person who used it, until the day ends" do
    use!(@tape, @shelf_a, 2, job_reference: "RO 4512")
    reset! # another device: a new session
    sign_in @user
    get usage_path(**org, item_id: @glue.id)
    assert_select "input#job_reference[value='RO 4512']"

    sign_in add_member(@org, nil, "owner").user
    get usage_path(**org, item_id: @glue.id)
    assert_select "input#job_reference:not([value])", 1, "someone else's"

    travel_to @org.zone.now.tomorrow.beginning_of_day + 1.hour do
      reset! # the last session timed out overnight
      sign_in @user
      get usage_path(**org, item_id: @glue.id)
      assert_select "input#job_reference:not([value])", 1, "tomorrow starts afresh"
    end
  end

  test "a use waiting for approval keeps its job reference, and the approver doesn't take on the habit" do
    @org.update!(require_adjustment_approval: true)
    member = add_member(@org, nil, "member")
    adjustment = Inventory::Adjustment.new(change: "remove", quantity: "2", reason: "usage", job_reference: "WO-88")
    adjustment.assign_attributes(organization: @org, actor: member, item: @tape, location: @van, idempotency_key: SecureRandom.uuid)
    assert adjustment.save, adjustment.errors.full_messages.to_sentence
    assert adjustment.pending_approval?
    assert_equal "WO-88", StockHabits.new(member).job_reference_today

    Inventory::AdjustmentApproval.approve!(request: adjustment.request, actor: @owner)
    assert_equal 2, level(@tape, @van)
    owner = StockHabits.new(@owner)
    assert_nil owner.job_reference_today
    assert_nil owner.last_taken_from(@tape)
    assert_not_includes owner.recent_place_ids, @van.id
  end

  # ---- moving ----------------------------------------------------------------------------

  test "Move goes on to the next item, and starts To where you last moved something" do
    get new_transfer_path(**org, item_id: @tape.id)
    assert_equal [ "Shelf A · 36 ea", "Van 2 · 4 ea" ], css_select("select#from_location_id option").map(&:text), "only where it is"
    assert_select "#from-location-path", text: "Stores › Aisle 01 › Shelf A"
    assert_select "select#to_location_id option[selected]", count: 0

    post transfers_path(**org, item_id: @tape.id), params: { from_location_id: @shelf_a.id, to_location_id: @van.id, idempotency_key: SecureRandom.uuid,
                                                             transfer: { quantity: "6" } }
    assert_redirected_to new_transfer_path(org)
    follow_redirect!
    assert_match "Moved 6 ea of Tape from Shelf A to Van 2.", response.body

    get new_transfer_path(**org, item_id: @glue.id)
    assert_equal [ "Van 2" ], chosen("to_location_id")
    get new_transfer_path(**org, item_id: @tape.id, from_location_id: @van.id)
    assert_select "select#to_location_id option[value='#{@van.id}']", 0, "not where it's coming from"
  end

  # ---- deliveries ------------------------------------------------------------------------

  test "Add what came in asks only how many, the lot and its expiry, and always adds it as received" do
    fridge = create_location(@org, name: "Fridge")
    milk = create_item(@org, name: "Oat milk", track_expiry: true)
    get new_adjustment_path(**org, change: "add", return_to: "deliveries", item_id: milk.id)
    assert_select "h1", "Add what came in"
    assert_select "input[name='adjustment[lot_number]'][required]"
    assert_select "input[name='adjustment[lot_expires_on]'][required]"
    assert_select "label", text: "Expires"
    assert_select "[name='adjustment[reason]'][type=hidden][value=receipt]"
    assert_select "select[name='adjustment[reason]'], input[name='adjustment[note]'], input[name='adjustment[job_reference]'], input[type=radio][name='adjustment[change]']", count: 0

    post adjustments_path(**org, item_id: milk.id), params: { location_id: fridge.id, return_to: "deliveries", idempotency_key: SecureRandom.uuid,
                                                              adjustment: { change: "add", reason: "receipt", quantity: "6", lot_number: "B15" } }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Enter when lot B15 expires/

    post adjustments_path(**org, item_id: milk.id), params: { location_id: fridge.id, return_to: "deliveries", idempotency_key: SecureRandom.uuid,
                                                              adjustment: { change: "remove", reason: "damage", note: "sneaky", quantity: "6", lot_number: "B15", lot_expires_on: "2026-12-20" } }
    assert_redirected_to deliveries_path(org)
    follow_redirect!
    assert_match "Added 6 ea of Oat milk, lot B15, to Fridge.", response.body
    movement = StockMovement.where(item: milk).last
    assert_equal [ "receipt", 6, nil ], [ movement.reason, movement.quantity_delta.to_i, movement.stock_transaction.note ]

    post adjustments_path(**org, item_id: milk.id), params: { location_id: fridge.id, return_to: "deliveries", idempotency_key: SecureRandom.uuid,
                                                              adjustment: { quantity: "2", lot_number: "b15" } }
    assert_redirected_to deliveries_path(org), "a lot already here has its date"
    assert_equal 8, level(milk, fridge, lot: milk.lots.find_by!(number: "B15"))
  end

  test "Update stock asks when a new lot expires, for an item that keeps track" do
    milk = create_item(@org, name: "Oat milk", track_expiry: true)
    post adjustments_path(**org, item_id: milk.id), params: { location_id: @shelf_a.id, idempotency_key: SecureRandom.uuid,
                                                              adjustment: { change: "add", reason: "receipt", quantity: "6", lot_number: "B16" } }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Enter when lot B16 expires/
    beans = create_item(@org, name: "Beans", track_lots: true)
    post adjustments_path(**org, item_id: beans.id), params: { location_id: @shelf_a.id, idempotency_key: SecureRandom.uuid,
                                                               adjustment: { change: "add", reason: "receipt", quantity: "6", lot_number: "L1" } }
    assert_response :see_other, "no date needed where expiry isn't kept"
  end

  # ---- waste -----------------------------------------------------------------------------

  test "throwing out an expired lot starts at all of it" do
    milk = create_item(@org, name: "Oat milk", track_expiry: true)
    old = milk.lots.create!(organization: @org, number: "B13", expires_on: @org.zone.today)
    fresh = milk.lots.create!(organization: @org, number: "B14", expires_on: @org.zone.today + 10)
    post_stock(@org, @clerk, [ ledger_line(milk, @shelf_a, 6, "receipt", lot: old), ledger_line(milk, @shelf_a, 12, "receipt", lot: fresh) ])

    get waste_path(**org, item_id: milk.id, location_id: @shelf_a.id, lot_id: old.id, reason: "expired")
    assert_select "input#quantity[value='6']"
    get waste_path(**org, item_id: milk.id, location_id: @shelf_a.id, lot_id: old.id)
    assert_select "input#quantity[value='6']", 1, "past its date"
    get waste_path(**org, item_id: milk.id, location_id: @shelf_a.id, lot_id: fresh.id)
    assert_select "input#quantity[value='1']"
    get waste_path(**org, item_id: milk.id, location_id: @shelf_a.id, lot_id: fresh.id, reason: "expired")
    assert_select "input#quantity[value='12']"
    assert_select "option[value='#{old.id}'][data-whole][data-available='6']"
  end

  # ---- check-outs ------------------------------------------------------------------------

  test "check-outs can be searched by item or person, and a tool's page offers Check out" do
    drill = create_item(@org, name: "Hammer drill", item_type: "equipment")
    saw = create_item(@org, name: "Band saw", item_type: "equipment")
    stock!(drill, @shelf_a, 2, actor: @clerk)
    stock!(saw, @shelf_a, 1, actor: @clerk)
    get item_path(drill, **org)
    assert_select "a[href=?]", new_checkout_path(**org, item_id: drill.id), text: /Check out/
    get item_path(@tape, **org)
    assert_select "a[href^=?]", new_checkout_path(org), { text: /Check out/, count: 0 }, "not for supplies"

    [ drill, saw ].each do |item|
      post checkouts_path(org.merge(item_id: item.id)), params: { idempotency_key: SecureRandom.uuid, holder: "new", new_person_name: item == drill ? "Luc Tremblay" : "Mei Lin",
                                                                   location_id: @shelf_a.id, checkout: { quantity: "1" } }
    end
    get checkouts_path(**org, q: "drill")
    assert_select "a", text: /Hammer drill/
    assert_select "a", text: /Band saw/, count: 0
    get checkouts_path(**org, q: "mei")
    assert_select "a", text: /Band saw/
    assert_select "a", text: /Hammer drill/, count: 0
    get checkouts_path(**org, q: "zzqx")
    assert_select "[role=status]", text: "Nothing checked out matches “zzqx”."
    assert_select "input[type=search][name=q][value=zzqx]"
  end

  # ---- receiving -------------------------------------------------------------------------

  test "receiving offers your recent places first" do
    use!(@glue, @shelf_b, 1)
    vendor = @org.vendors.create!(name: "Acme")
    post purchase_orders_path(org), params: { purchase_order: { vendor_id: vendor.id, ship_to_location_id: @van.id,
                                                                lines_attributes: { "0" => { item_id: @tape.id, quantity_ordered: "5", unit_cost: "1", units_per_package: "1" } } } }
    po = @org.purchase_orders.last
    post submit_purchase_order_path(po, **org)
    post mark_ordered_purchase_order_path(po, **org)
    get new_purchase_order_receipt_path(po, **org)
    assert_equal [ "Stores › Aisle 01 › Shelf B" ], options("Your recent places")
    assert_equal [ "Van 2" ], chosen("location_id"), "still where it's shipping to"
  end

  # ---- offline ---------------------------------------------------------------------------

  test "the device's copy carries today's job reference and this person's places" do
    use!(@tape, @van, 1, job_reference: "RO 77")
    post transfers_path(**org, item_id: @tape.id), params: { from_location_id: @shelf_a.id, to_location_id: @shelf_b.id, idempotency_key: SecureRandom.uuid,
                                                             transfer: { quantity: "1" } }
    get "/o/#{@org.slug}/offline/catalog"
    person = response.parsed_body["person"]
    assert_equal "RO 77", person["job_reference"]
    assert_equal @org.zone.now.end_of_day.to_i, Time.iso8601(person["job_reference_until"]).to_i
    assert_equal [ @shelf_b.id, @shelf_a.id, @van.id ], person["recent_place_ids"].first(3).sort_by { |id| [ @shelf_b.id, @shelf_a.id, @van.id ].index(id) }
    assert_equal @shelf_b.id, person["last_destination_id"]
    location = response.parsed_body["locations"].find { |l| l["id"] == @shelf_b.id }
    assert location.key?("position")
  end
end
