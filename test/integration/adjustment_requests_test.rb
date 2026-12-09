require "test_helper"

class AdjustmentRequestsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @owner_user, @owner = setup_org
    @org.update!(require_adjustment_approval: true)
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    stock!(@item, @shelf, 10, actor: @owner)
    @member_user = add_member(@org, nil, "member").user
    @manager_user = add_member(@org, nil, "manager").user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def request_removal(quantity: "4", key: SecureRandom.uuid)
    post adjustments_path(**org, item_id: @item.id, location_id: @shelf.id),
         params: { idempotency_key: key, adjustment: { change: "remove", quantity:, reason: "damage", note: "Torn box" } }
    @org.adjustment_requests.order(:id).last
  end

  test "a use waiting for approval keeps its job reference, and the stock change gets it when approved (ADR-064)" do
    @org.update!(use_case: "trades")
    sign_in @member_user
    post usage_path(org), params: { item_id: @item.id, location_id: @shelf.id, quantity: "3", job_reference: "RO 4512", idempotency_key: SecureRandom.uuid }
    request = @org.adjustment_requests.order(:id).last
    assert_equal [ "usage", "RO 4512" ], [ request.reason, request.job_reference ]
    assert_equal 10, @item.reload.quantity_on_hand

    sign_in @manager_user
    get adjustment_request_path(request, **org)
    assert_select "p", text: /Job reference:\s*RO 4512/
    post approve_adjustment_request_path(request, **org)
    assert_equal [ 7, "RO 4512" ], [ @item.reload.quantity_on_hand, request.reload.stock_transaction.job_reference ]
    get stock_transaction_path(request.stock_transaction, **org)
    assert_select "p", text: /Job reference:\s*RO 4512/
  end

  test "a member asks, sees it waiting, and a manager approves it" do
    sign_in @member_user
    get new_adjustment_path(**org, item_id: @item.id, location_id: @shelf.id)
    assert_select "p", text: /need approval before stock changes/

    request = request_removal
    assert_redirected_to item_path(@item, **org)
    follow_redirect!
    assert_select "[role=status], .flash, body", text: /Sent for approval \(#{request.reference}\)/
    assert_select "#pending-requests"
    assert_select "nav a", text: /My requests/
    assert_equal 10, @item.reload.quantity_on_hand

    sign_in @manager_user
    get adjustment_requests_path(org)
    assert_select "a[href=?]", adjustment_request_path(request, **org)
    get adjustment_request_path(request, **org)
    assert_response :success
    assert_select "form[action=?]", approve_adjustment_request_path(request, **org)

    post approve_adjustment_request_path(request, **org), params: { note: "Checked" }
    assert_redirected_to adjustment_requests_path(org)
    assert request.reload.approved?
    assert_equal 6, @item.reload.quantity_on_hand

    get stock_transaction_path(request.stock_transaction, **org)
    assert_select "a", text: request.reference

    sign_in @member_user
    get adjustment_request_path(request, **org)
    assert_select "span", text: "Approved"
    assert_select "form[action=?]", approve_adjustment_request_path(request, **org), count: 0
  end

  test "approvers tick several waiting requests and approve them together" do
    sign_in @member_user
    first, second, third = 3.times.map { request_removal }

    sign_in @manager_user
    get adjustment_requests_path(**org, tab: "pending")
    assert_select "form[action=?]", approve_selected_adjustment_requests_path(org) do
      assert_select "input[type=checkbox][data-action='bulk-select#toggleAll']"
      assert_select "input[name='ids[]']:not([disabled])", 3
      assert_select "input[name=note]"
      assert_select "button", text: "Approve selected"
    end
    assert_select "span.tabular-nums", text: /Now\s*10\s*→\s*after approval\s*6/

    post approve_selected_adjustment_requests_path(org), params: { ids: [ third.id, second.id, first.id ], note: "Weekly review" }
    assert_redirected_to adjustment_requests_path(**org, tab: "pending")
    assert_equal "Approved 2 requests — stock updated.", flash[:notice]
    assert_match "1 not approved. #{third.reference}: ", flash[:alert]
    assert_match "2 ea available, 4 ea requested", flash[:alert]
    assert [ first, second ].all? { |r| r.reload.approved? && r.decision_note == "Weekly review" }
    assert third.reload.pending?
    assert_equal 2, @item.reload.quantity_on_hand

    follow_redirect!
    assert_select "span.text-info", text: /Stock changed since asked \(was 10/
  end

  test "approving selected requests only reaches requests this approver can decide" do
    sign_in @member_user
    request = request_removal
    outsider_org, outsider_user, outsider = setup_org
    outsider_org.update!(require_adjustment_approval: true)
    foreign_item = create_item(outsider_org)
    foreign_loc = create_location(outsider_org)
    stock!(foreign_item, foreign_loc, 5, actor: outsider)
    foreign = Inventory::Adjustment.new(change: "remove", quantity: "1", reason: "usage")
    foreign.organization, foreign.actor, foreign.item, foreign.location = outsider_org, add_member(outsider_org, nil, "member"), foreign_item, foreign_loc
    foreign.idempotency_key = SecureRandom.uuid
    assert foreign.save && foreign.pending_approval?

    post approve_selected_adjustment_requests_path(org), params: { ids: [ request.id ] }
    assert_response :see_other
    assert_match "can't approve stock changes", flash[:alert], "members can't bulk approve"

    restricted = add_member(@org, nil, "manager", locations: [ create_location(@org, name: "Back room") ]).user
    sign_in restricted
    post approve_selected_adjustment_requests_path(org), params: { ids: [ request.id, foreign.request.id ] }
    assert_equal "2 not approved. 2 requests couldn't be found", flash[:alert]
    assert_nil flash[:notice]
    assert request.reload.pending?
    assert foreign.request.reload.pending?

    sign_in @manager_user
    post approve_selected_adjustment_requests_path(org), params: { ids: [ "" ] }
    assert_equal "Select the requests to approve.", flash[:alert]
    post approve_selected_adjustment_requests_path(org), params: { ids: (1..101).to_a }
    assert_match "up to 100", flash[:alert]
    assert request.reload.pending?
  end

  test "an approver's own request can't be ticked or bulk approved" do
    sign_in @member_user
    own = request_removal(quantity: "1")
    @org.memberships.find_by!(user: @member_user).update!(role: @org.roles.find_by!(key: "manager")) # promoted while it waited
    other = add_member(@org, nil, "member").user
    sign_in other
    theirs = request_removal(quantity: "1")

    sign_in @member_user
    get adjustment_requests_path(**org, tab: "pending")
    # Not offered or counted as waiting for them (ADR-074): said apart, with a link to their own.
    assert_select "input[name='ids[]'][value='#{own.id}']", count: 0
    assert_select "input[name='ids[]'][value='#{theirs.id}']:not([disabled])"
    assert_match "1 request of yours", response.body
    get dashboard_path(org)
    assert_match "1 stock change waiting for approval", response.body, "their own isn't counted as waiting for them"
    post approve_selected_adjustment_requests_path(org), params: { ids: [ own.id, theirs.id ] }
    assert_match "Someone else needs to approve", flash[:alert]
    assert own.reload.pending?
    assert theirs.reload.approved?
  end

  test "double-submitting the form records one request" do
    sign_in @member_user
    request_removal(key: "same-form")
    request_removal(key: "same-form")
    assert_equal 1, @org.adjustment_requests.count
  end

  test "rejecting needs a reason; the requester can withdraw" do
    sign_in @member_user
    first = request_removal
    second = request_removal

    sign_in @manager_user
    post reject_adjustment_request_path(first, **org), params: { reason: "" }
    assert_redirected_to adjustment_request_path(first, **org)
    assert first.reload.pending?
    post reject_adjustment_request_path(first, **org), params: { reason: "Recount first" }
    assert first.reload.rejected?
    assert_redirected_to adjustment_request_path(second, **org), "goes on to the next waiting request"

    sign_in @member_user
    post cancel_adjustment_request_path(second, **org)
    assert second.reload.cancelled?
    assert_equal 10, @item.reload.quantity_on_hand
  end

  test "only reviewers and the requester can see a request, and only reviewers decide" do
    sign_in @member_user
    request = request_removal

    other_member = add_member(@org, nil, "member").user
    sign_in other_member
    get adjustment_request_path(request, **org)
    assert_response :not_found
    get adjustment_requests_path(**org, tab: "pending")
    assert_select "a[href=?]", adjustment_request_path(request, **org), count: 0
    post approve_adjustment_request_path(request, **org)
    assert_response :not_found

    sign_in @member_user
    post approve_adjustment_request_path(request, **org)
    assert_response :see_other # HTML form posts redirect back with the reason
    assert_match "can't approve stock changes at Shelf", flash[:alert]
    assert request.reload.pending?

    viewer = add_member(@org, nil, "viewer").user
    sign_in viewer
    get adjustment_requests_path(org)
    assert_response :forbidden

    outsider_org, outsider, = setup_org
    sign_in outsider
    get adjustment_request_path(request, script_name: "/o/#{outsider_org.slug}")
    assert_response :not_found
  end

  test "the API returns 202 with the request, and replays it" do
    token = ApiToken.issue!(organization: @org, user: @member_user, name: "Scanner", scopes: %w[read stock])
    headers = { "Authorization" => "Bearer #{token.token}", "Accept" => "application/json", "Idempotency-Key" => "api-1" }
    params = { item_id: @item.id, location_id: @shelf.id, change: "remove", quantity: "2", reason: "usage" }

    post "/api/v1/adjustments", params:, headers:, as: :json
    assert_response :accepted
    body = response.parsed_body
    assert_equal false, body["changed"]
    assert_equal "pending", body.dig("approval_request", "status")
    assert_equal "-2", body.dig("approval_request", "quantity_change")

    post "/api/v1/adjustments", params:, headers:, as: :json
    assert_response :ok
    assert_equal body.dig("approval_request", "id"), response.parsed_body.dig("approval_request", "id")
    assert_equal 1, @org.adjustment_requests.count
    assert_equal "api", @org.adjustment_requests.sole.source
  end

  test "offline adjustments that need approval are accepted as pending, once" do
    token = ApiToken.issue!(organization: @org, user: @member_user, name: "Phone", scopes: %w[sync])
    headers = { "Authorization" => "Bearer #{token.token}", "Accept" => "application/json" }
    mutation = { id: "op-1", type: "adjustment.create", recorded_at: Time.current.iso8601,
                 payload: { item_id: @item.id, location_id: @shelf.id, change: "add", quantity: "3", reason: "found" } }

    2.times do
      post "/api/v1/sync/mutations", params: { mutations: [ mutation ], sent_at: Time.current.iso8601 }, headers:, as: :json
      assert_response :success
      result = response.parsed_body["results"].sole
      assert_equal "applied", result["status"]
      assert_equal "pending", result.dig("data", "approval_status")
    end
    request = @org.adjustment_requests.sole
    assert_equal [ "offline", BigDecimal(3) ], [ request.source, request.quantity_change ]
    assert_equal 10, @item.reload.quantity_on_hand
  end

  test "new items with starting stock wait for approval" do
    sign_in @member_user
    post items_path(org), params: { idempotency_key: SecureRandom.uuid, item: { name: "Helmets" }, initial_quantity: "6", location_id: @shelf.id }
    item = @org.items.find_by!(name: "Helmets")
    assert_match "waiting for approval", flash[:notice]
    assert_equal 0, item.quantity_on_hand
    assert_equal "item_create", item.adjustment_requests.sole.source
  end

  test "admins turn approvals on and set a threshold" do
    @org.update!(require_adjustment_approval: false)
    sign_in @owner_user
    get settings_organization_path(org)
    assert_select "input[name='organization[require_adjustment_approval]'][type=checkbox]"
    patch settings_organization_path(org), params: { organization: { require_adjustment_approval: "1", adjustment_approval_threshold: "5" } }
    @org.reload
    assert @org.require_adjustment_approval
    assert_equal BigDecimal(5), @org.adjustment_approval_threshold
  end

  test "approvers see the waiting count in the navigation" do
    sign_in @member_user
    request_removal
    sign_in @manager_user
    get dashboard_path(org)
    assert_select "nav a", text: /Approvals\s*1/
  end
end
