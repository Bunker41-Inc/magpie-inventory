require "test_helper"

# Stock changes made in the web app with no connection, sent when it's back (ADR-049): the same operations and
# outcomes as the native apps' queue, with the session.
class OfflineMutationsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van")
    @oil = create_item(@org, name: "Oil", track_lots: true)
    @soon = @oil.lots.create!(organization: @org, number: "A", expires_on: 1.month.from_now.to_date)
    @later = @oil.lots.create!(organization: @org, number: "B", expires_on: 1.year.from_now.to_date)
    [ @soon, @later ].each { |lot| post_stock(@org, @owner, ledger_line(@oil, @shop, 10, "initial", lot:)) }
    sign_in @user
  end

  def send_changes(*mutations)
    post "/o/#{@org.slug}/offline/mutations", params: { mutations:, sent_at: Time.current.iso8601 }, as: :json
    assert_response :success
    response.parsed_body["results"]
  end

  def level(location, lot) = StockLevel.find_by(item: @oil, location:, lot:)&.quantity.to_i

  test "a move and a use on a job, each with its lot, apply once however often they're sent" do
    move = { id: SecureRandom.uuid, type: "transfer.create", recorded_at: 5.minutes.ago.iso8601,
             payload: { item_id: @oil.id, from_location_id: @shop.id, to_location_id: @van.id, quantity: "3", lot_id: @later.id } }
    use = { id: SecureRandom.uuid, type: "adjustment.create", recorded_at: 4.minutes.ago.iso8601,
            payload: { item_id: @oil.id, location_id: @van.id, change: "remove", reason: "usage", quantity: "1", lot_id: @later.id, job_reference: "RO 4512" } }

    assert_equal %w[applied applied], send_changes(move, use).map { |r| r["status"] }
    assert_equal [ 7, 2, 10 ], [ level(@shop, @later), level(@van, @later), level(@shop, @soon) ], "the lot chosen, not the first to expire"
    assert_equal "RO 4512", StockMovement.where(item: @oil, reason: "usage").sole.stock_transaction.job_reference

    replay = send_changes(move, use)
    assert replay.all? { |r| r["status"] == "applied" && r["replayed"] }
    assert_equal [ 7, 2 ], [ level(@shop, @later), level(@van, @later) ]
  end

  test "a use queued before jobs were removed still applies, without its job (ADR-064)" do
    use = { id: SecureRandom.uuid, type: "adjustment.create",
            payload: { item_id: @oil.id, location_id: @shop.id, change: "remove", reason: "usage", quantity: "1", lot_id: @soon.id, job_id: 42 } }
    assert_equal "applied", send_changes(use).sole["status"]
    assert_equal 9, level(@shop, @soon)
    assert_nil StockMovement.where(item: @oil, reason: "usage").sole.stock_transaction.job_reference
  end

  test "a new lot received offline, and a change the server can't apply comes back refused with why" do
    received = { id: SecureRandom.uuid, type: "adjustment.create",
                 payload: { item_id: @oil.id, location_id: @van.id, change: "add", reason: "receipt", quantity: "4", lot_number: "C", lot_expires_on: 2.years.from_now.to_date.iso8601 } }
    too_many = { id: SecureRandom.uuid, type: "transfer.create",
                 payload: { item_id: @oil.id, from_location_id: @shop.id, to_location_id: @van.id, quantity: "50", lot_id: @soon.id } }

    results = send_changes(received, too_many)
    assert_equal "applied", results.first["status"]
    assert_equal 2.years.from_now.to_date, @oil.lots.find_by!(number: "C").expires_on
    assert_equal [ "conflict", "insufficient_stock" ], results.last.values_at("status", "code")
    assert_equal 10, level(@shop, @soon)
  end

  test "a delivery checked in offline is received once, and receiving more than was ordered comes back for a person" do
    @org.update!(features: @org.features | %w[purchasing])
    tape = create_item(@org, name: "Tape")
    po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Supplier"), ship_to_location: @shop)
    line = po.lines.create!(organization: @org, item: tape, quantity_ordered: 10, unit_cost: 2)
    po.update_columns(status: "ordered", ordered_at: Time.current)
    receive = { id: SecureRandom.uuid, type: "purchase_order.receive",
                payload: { purchase_order_id: po.id, location_id: @shop.id, quantities: { line.id => "6" }, notes: "Slip 4471" } }

    assert_equal "applied", send_changes(receive).sole["status"]
    assert send_changes(receive).sole["replayed"]
    assert_equal [ 6, "partially_received" ], [ StockLevel.where(item: tape, location: @shop).sum(:quantity).to_i, po.reload.status ]
    assert_equal "Slip 4471", po.receipts.sole.notes

    too_many = { id: SecureRandom.uuid, type: "purchase_order.receive", payload: { purchase_order_id: po.id, location_id: @shop.id, quantities: { line.id => "9" } } }
    assert_equal [ "conflict", "purchasing" ], send_changes(too_many).sole.values_at("status", "code")
    assert_equal 6, StockLevel.where(item: tape, location: @shop).sum(:quantity).to_i
  end

  test "picks made offline and completing the list apply in order, once; picking more than was asked comes back" do
    @org.update!(features: @org.features | %w[pick_lists])
    gloves = create_item(@org, name: "Gloves")
    stock!(gloves, @shop, 10, actor: @owner)
    list = @org.pick_lists.create!(name: "Van kit")
    line = list.lines.create!(item: gloves, location: @shop, quantity_requested: 4)
    Picking::Workflow.ready!(list:, actor: @owner)
    pick = ->(quantity, mode = "add") { { id: SecureRandom.uuid, type: "pick.record", payload: { pick_list_id: list.id, line_id: line.id, quantity:, mode: } } }
    first = pick.("1")

    results = send_changes(first, pick.("2"), pick.("9", "set"))
    assert_equal [ "applied", "applied", "conflict" ], results.map { |r| r["status"] }
    assert_equal "picking", results.last["code"]
    send_changes(first)
    assert_equal 3, line.reload.quantity_picked, "the replayed pick isn't added again"

    complete = { id: SecureRandom.uuid, type: "pick_list.complete", payload: { pick_list_id: list.id, shortage_reason: "Only 3 on the shelf" } }
    assert_equal "applied", send_changes(complete).sole["status"]
    assert_equal [ "completed", 7 ], [ list.reload.status, StockLevel.where(item: gloves, location: @shop).sum(:quantity).to_i ]
  end

  test "lending something out offline and taking it back, once each; someone new is kept only if lending works" do
    @org.update!(features: @org.features | %w[checkouts])
    drill = create_item(@org, name: "Drill")
    stock!(drill, @shop, 3, actor: @owner)
    out = { id: SecureRandom.uuid, type: "checkout.create",
            payload: { item_id: drill.id, location_id: @shop.id, quantity: "2", holder: "new", new_person_name: "Sam Rivera", due_at: 3.days.from_now.to_date.iso8601, job_id: 42 } }

    result = send_changes(out).sole
    assert_equal "applied", result["status"]
    checkout = @org.checkouts.find(result.dig("data", "checkout_id"))
    assert_equal [ "Sam Rivera", 2 ], [ checkout.person.name, checkout.quantity ], "a stray job_id from an old queue is ignored"
    assert send_changes(out).sole["replayed"]
    assert_equal 1, StockLevel.where(item: drill, location: @shop).sum(:quantity).to_i

    back = { id: SecureRandom.uuid, type: "checkout.return", payload: { checkout_id: checkout.id, quantity: "2", outcome: "returned", location_id: @van.id } }
    assert_equal "applied", send_changes(back).sole["status"]
    assert_equal [ "returned", 2 ], [ checkout.reload.status, StockLevel.where(item: drill, location: @van).sum(:quantity).to_i ]

    too_many = { id: SecureRandom.uuid, type: "checkout.create", payload: { item_id: drill.id, location_id: @shop.id, quantity: "5", holder: "new", new_person_name: "Pat Lee" } }
    assert_equal "rejected", send_changes(too_many).sole["status"]
    assert_not @org.people.exists?(name: "Pat Lee")
  end

  test "only the signed-in member's organization" do
    other = create_organization
    post "/o/#{other.slug}/offline/mutations", params: { mutations: [ { id: "x", type: "transfer.create", payload: {} } ] }, as: :json
    assert_response :not_found
  end
end
