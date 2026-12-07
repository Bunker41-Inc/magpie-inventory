require "test_helper"

class WorkflowPagesTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: %w[checkouts jobs purchasing pick_lists])
    @shop = create_location(@org, name: "Shop")
    @item = create_item(@org, name: "Ladder", item_type: "equipment")
    stock!(@item, @shop, 3, actor: @owner)
    @vendor = @org.vendors.create!(name: "Acme")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }
  def stock_unit(item, unit) = post_stock(@org, @owner, ledger_line(item, @shop, 1, "initial", item_unit: unit))

  test "a lot-tracked item checks out from the lot that expires first, and comes back to the same lot" do
    oil = create_item(@org, name: "Gear oil", track_lots: true)
    old, fresh = [ [ "A1", 1.month ], [ "B2", 1.year ] ].map do |number, life|
      oil.lots.create!(organization: @org, number:, expires_on: life.from_now.to_date).tap { |lot| post_stock(@org, @owner, ledger_line(oil, @shop, 5, "initial", lot:)) }
    end
    get new_checkout_path(org.merge(item_id: oil.id))
    assert_select "select[name=location_id] option", 1, "one choice per place, not per lot"
    assert_select "select[name=lot_id] option[selected][value=?]", old.id.to_s
    assert_select "select[name=lot_id] option[value=?]", fresh.id.to_s

    post checkouts_path(org.merge(item_id: oil.id)), params: { idempotency_key: "lot-out", holder: "user:#{@user.id}", location_id: @shop.id, lot_id: fresh.id, checkout: { quantity: "2" } }
    checkout = @org.checkouts.find_by!(item: oil)
    assert_equal fresh, checkout.lot
    assert_equal [ 5, 3 ], [ level(oil, @shop, lot: old), level(oil, @shop, lot: fresh) ]
    get checkout_path(checkout, **org)
    assert_select "dd", /lot B2/

    post checkout_returns_path(checkout, **org), params: { idempotency_key: "lot-in", location_id: @shop.id, check_in: { quantity: "2", outcome: "returned" } }
    assert_equal "returned", checkout.reload.status
    assert_equal 5, level(oil, @shop, lot: fresh)
  end

  test "a job's Return unused starts on Returned, the reason that comes off what the job used" do
    job = @org.jobs.create!(name: "Site A")
    get job_path(job, **org)
    assert_select "a[href=?]", new_adjustment_path(org.merge(job_id: job.id, change: "add", reason: "return")), text: /Return unused/
    get new_adjustment_path(org.merge(item_id: @item.id, job_id: job.id, change: "add", reason: "return"))
    assert_select "input[name='adjustment[reason]'][value=return][checked], select[name='adjustment[reason]'] option[selected][value=return]"
    get new_adjustment_path(org.merge(item_id: @item.id, change: "add", reason: "damage"))
    assert_select "input[name='adjustment[reason]'][value=receipt][checked], select[name='adjustment[reason]'] option[selected][value=receipt]"
  end

  test "every workflow screen renders" do
    job = @org.jobs.create!(name: "Site A")
    po = @org.purchase_orders.create!(vendor: @vendor)
    po.lines.create!(organization: @org, item: @item, quantity_ordered: 2, unit_cost: 10)
    list = @org.pick_lists.create!(name: "PL")
    list.lines.create!(item: @item, location: @shop, quantity_requested: 1)
    person = @org.people.create!(name: "Pat")
    [ checkouts_path(org), new_checkout_path(org), new_checkout_path(org.merge(item_id: @item.id)), people_path(org), new_person_path(org), person_path(person, **org),
      jobs_path(org), new_job_path(org), job_path(job, **org), edit_job_path(job, **org),
      purchase_orders_path(org), new_purchase_order_path(org), purchase_order_path(po, **org), edit_purchase_order_path(po, **org), reorder_suggestions_path(org),
      pick_lists_path(org), new_pick_list_path(org), pick_list_path(list, **org), edit_pick_list_path(list, **org),
      notifications_path(org), notifications_path(org.merge(tab: "attention")), notification_settings_path(org) ].each do |path|
      get path
      assert_response :success, "GET #{path}"
    end
    get pdf_purchase_order_path(po, **org)
    assert_equal "application/pdf", response.media_type
    get sheet_pick_list_path(list, **org)
    assert_equal "application/pdf", response.media_type

    # One name for one thing: the people who borrow are Borrowers; the team is Settings › People.
    get people_path(org)
    assert_select "h1", "Borrowers"
    assert_select "a[href=?]", new_person_path(org), text: "Add borrower"
    get checkouts_path(org)
    assert_select "a[href=?]", people_path(org), text: /Borrowers/
  end

  test "check out and check in through the UI" do
    post checkouts_path(org.merge(item_id: @item.id)), params: { idempotency_key: "k", holder: "user:#{@user.id}", location_id: @shop.id, checkout: { quantity: "1" } }
    checkout = @org.checkouts.sole
    assert_redirected_to checkout_path(checkout, **org)
    assert_equal @user, checkout.person.user
    post checkout_returns_path(checkout, **org), params: { idempotency_key: "r", location_id: @shop.id, check_in: { quantity: "1", outcome: "returned" } }
    assert_equal "returned", checkout.reload.status
    assert_equal 3, level(@item, @shop)
  end

  test "create, submit, order and receive a purchase order through the UI" do
    post purchase_orders_path(org), params: { purchase_order: { vendor_id: @vendor.id, ship_to_location_id: @shop.id,
                                                                lines_attributes: { "0" => { item_id: @item.id, quantity_ordered: "5", unit_cost: "12", units_per_package: "1" } } } }
    po = @org.purchase_orders.last
    assert_equal 1, po.lines.count
    post submit_purchase_order_path(po, **org)
    assert po.reload.approved?
    post mark_ordered_purchase_order_path(po, **org)
    get new_purchase_order_receipt_path(po, **org)
    assert_response :success
    post purchase_order_receipts_path(po, **org), params: { idempotency_key: "rk", location_id: @shop.id, quantities: { po.lines.first.id => "5" } }
    assert po.reload.received?
    assert_equal 8, level(@item, @shop)
  end

  test "receiving lists only what's still expected; lines already here are folded away and not walked" do
    bolts = create_item(@org, name: "Bolts")
    post purchase_orders_path(org), params: { purchase_order: { vendor_id: @vendor.id, ship_to_location_id: @shop.id,
                                                                lines_attributes: { "0" => { item_id: @item.id, quantity_ordered: "5", unit_cost: "12", units_per_package: "1" },
                                                                                    "1" => { item_id: bolts.id, quantity_ordered: "4", unit_cost: "1", units_per_package: "1" } } } }
    po = @org.purchase_orders.last
    post submit_purchase_order_path(po, **org)
    post mark_ordered_purchase_order_path(po, **org)
    first = po.lines.find_by(item: @item)
    post purchase_order_receipts_path(po, **org), params: { idempotency_key: "r1", location_id: @shop.id, quantities: { first.id => "5" } }

    get new_purchase_order_receipt_path(po, **org)
    assert_select "[data-walk-step]", 1
    assert_select "[data-walk-step][data-walk-name=Bolts]"
    assert_select "details summary", text: /Already received \(1\)/
    assert_select "details input[name='quantities[#{first.id}]']", 1, "an extra delivery of a finished line can still be added"

    post purchase_order_receipts_path(po, **org), params: { idempotency_key: "r2", location_id: @shop.id, quantities: { po.lines.find_by(item: bolts).id => "4" } }
    get new_purchase_order_receipt_path(po, **org)
    assert_select "h2, h3, p", text: "Everything on this order is here"
    assert_select "[data-walk-step]", 0
  end

  test "scan to pick records picks without changing stock" do
    list = @org.pick_lists.create!(name: "PL")
    list.lines.create!(item: @item, location: @shop, quantity_requested: 2)
    post ready_pick_list_path(list, **org)
    post pick_list_picks_path(list, **org, format: :json), params: { code: @item.code }, as: :json
    assert_equal "1", response.parsed_body.dig("line", "picked")
    assert_equal 3, level(@item, @shop)
  end

  test "a draft pick list can be deleted; one that's ready is cancelled instead" do
    draft = @org.pick_lists.create!(name: "Not going ahead")
    draft.lines.create!(item: @item, location: @shop, quantity_requested: 1)
    get pick_list_path(draft, **org)
    assert_select "form[action=?] button", pick_list_path(draft, **org), text: "Delete draft"
    delete pick_list_path(draft, **org)
    assert_redirected_to pick_lists_path(**org)
    assert_not PickList.exists?(draft.id)
    assert_equal draft.reference, AuditEvent.find_by!(organization: @org, action: "pick_list.deleted").data["reference"]

    ready = @org.pick_lists.create!(name: "Going ahead")
    ready.lines.create!(item: @item, location: @shop, quantity_requested: 1)
    post ready_pick_list_path(ready, **org)
    get pick_list_path(ready, **org)
    assert_select "button", text: "Delete draft", count: 0
    delete pick_list_path(ready, **org)
    assert PickList.exists?(ready.id)
    assert_match "cancel it instead", flash[:alert]
  end

  test "receiving asks for serial numbers and expiry dates, and the order shows what arrived" do
    @org.update!(features: %w[purchasing lots serials])
    turbo = create_item(@org, name: "Turbo", serialized: true)
    oil = create_item(@org, name: "Oil", track_expiry: true)
    po = @org.purchase_orders.create!(vendor: @vendor, ship_to_location: @shop)
    turbo_line = po.lines.create!(organization: @org, item: turbo, quantity_ordered: 2, unit_cost: 900)
    oil_line = po.lines.create!(organization: @org, item: oil, quantity_ordered: 1, unit_cost: 80, units_per_package: 20)
    post submit_purchase_order_path(po, **org)
    post mark_ordered_purchase_order_path(po, **org)

    get new_purchase_order_receipt_path(po, **org)
    assert_response :success
    assert_select "textarea[name='serials[#{turbo_line.id}]']"
    assert_select "button[data-scanner-mode-param=receive][data-scanner-context-param='#{turbo_line.id}']"
    assert_select "input[type=date][name='lot_expiries[#{oil_line.id}]']"
    assert_select "input[name='lots[#{oil_line.id}]']"

    params = { idempotency_key: "rk", location_id: @shop.id, quantities: { turbo_line.id => "2", oil_line.id => "1" },
               lots: { oil_line.id => "B-12" }, lot_expiries: { oil_line.id => "2027-03-01" } }
    post purchase_order_receipts_path(po, **org), params: params.merge(serials: { turbo_line.id => "T-1" })
    assert_response :unprocessable_content
    assert_match "enter 2 serial numbers", response.body
    assert_select "textarea[name='serials[#{turbo_line.id}]']", text: "T-1"

    post purchase_order_receipts_path(po, **org), params: params.merge(serials: { turbo_line.id => "T-1\nT-2" })
    assert po.reload.received?
    assert_equal %w[T-1 T-2], turbo.item_units.in_stock.order(:serial_number).pluck(:serial_number)
    get purchase_order_path(po, **org)
    assert_match "2 × Turbo (T-1 and T-2)", response.body
    assert_match "1 × Oil (lot B-12, exp. March 1, 2027)", response.body
  end

  test "picking by serial number and by lot from the pick list screen" do
    @org.update!(features: %w[pick_lists lots serials])
    radio = create_item(@org, name: "Radio", item_type: "equipment", serialized: true)
    units = %w[R-1 R-2].map do |serial|
      radio.item_units.create!(organization: @org, serial_number: serial, status: "retired").tap { |u| stock_unit(radio, u) }
    end
    oil = create_item(@org, name: "Oil", track_expiry: true)
    first, second = [ [ "A", 1.month ], [ "B", 1.year ] ].map do |number, life|
      oil.lots.create!(organization: @org, number:, expires_on: life.from_now.to_date).tap { |lot| post_stock(@org, @owner, ledger_line(oil, @shop, 10, "initial", lot:)) }
    end
    list = @org.pick_lists.create!(name: "PL")
    radio_line = list.lines.create!(item: radio, location: @shop, quantity_requested: 2)
    list.lines.create!(item: oil, location: @shop, quantity_requested: 4)
    post ready_pick_list_path(list, **org)
    oil_line = list.lines.find_by!(item: oil)
    assert_equal first, oil_line.lot

    get pick_list_path(list, **org)
    assert_select "##{dom_id(radio_line)} select[data-action*='pick-session#addUnit'] option", text: "R-1"
    assert_select "##{dom_id(oil_line)} select[data-action*='pick-session#chooseLot'] option[selected]", text: /\AA · exp\./

    post pick_list_picks_path(list, **org, format: :json), params: { code: radio.code }, as: :json
    assert_match "by its serial number", response.parsed_body["message"]
    post pick_list_picks_path(list, **org, format: :json), params: { code: "r-2" }, as: :json
    assert_equal [ "1", "R-2" ], response.parsed_body["line"].values_at("picked", "serial")
    assert_match "R-2", response.parsed_body["html"]
    post pick_list_picks_path(list, **org, format: :json), params: { line_id: radio_line.id, unit_id: units[0].id, mode: "add" }, as: :json
    assert response.parsed_body.dig("line", "done")

    post pick_list_picks_path(list, **org, format: :json), params: { line_id: oil_line.id, lot_id: second.id }, as: :json
    assert_equal "B", response.parsed_body.dig("line", "lot")
    post pick_list_picks_path(list, **org, format: :json), params: { code: "b" }, as: :json
    assert_equal "1", response.parsed_body.dig("line", "picked"), "a lot label picks on that lot's line"
    post pick_list_picks_path(list, **org, format: :json), params: { code: "A" }, as: :json
    assert_match "Lot A isn't on this pick list", response.parsed_body["message"]

    get sheet_pick_list_path(list, **org)
    assert_equal "application/pdf", response.media_type
    post complete_pick_list_path(list, **org)
    assert list.reload.completed?
    assert_equal 9, level(oil, @shop, lot: second)
    assert_equal 0, level(radio, @shop)
  end

  test "disabled features are blocked" do
    @org.update!(features: [])
    get checkouts_path(org)
    assert_redirected_to "/o/#{@org.slug}/"
    get purchase_orders_path(org)
    assert_redirected_to "/o/#{@org.slug}/"
  end

  test "viewers cannot place purchase orders" do
    viewer = create_user
    add_member(@org, viewer, "viewer")
    sign_in viewer
    get new_purchase_order_path(org)
    assert_response :forbidden
  end
end
