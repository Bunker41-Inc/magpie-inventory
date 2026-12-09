require "test_helper"

# What a simulated usability test with five first-time users turned up
# (docs/DECISIONS.md ADR-032), one test per finding fixed on the server side.
class UsabilityTestFixesTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @gloves = create_item(@org, name: "Gloves")
    stock!(@gloves, @shop, 10, actor: @owner)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def start_count
    post stock_counts_path(org), params: { stock_count: { name: "Shop", scope_kind: "locations", location_ids: [ @shop.id ], start_now: "1" } }
    @org.stock_counts.last
  end

  # ---- counting ---------------------------------------------------------------

  test "the count page's Done warning and tabs carry live numbers, and an approver finishes without a reviewer" do
    count = start_count
    get stock_count_path(count, **org)
    form = css_select("form[data-count-done]").first
    assert_equal "%{n} of %{total} not counted yet. Finish counting anyway? Next you'll check any differences before stock changes.", form["data-confirm-some"]
    assert_equal "Finish counting? Next you'll check any differences before stock changes.", form["data-confirm-all"]
    assert_match(/\A1 of 1 not counted yet/, form["data-turbo-confirm"])
    assert_select "[data-count-session-target=progress][data-counted='0'][data-total='1']"
    assert_select "a[data-count-tab=todo]", "To count (1)"
    assert_no_match(/reviewer/, response.body)

    post submit_stock_count_path(count, **org)
    assert_redirected_to finished_stock_count_path(count, **org)
    follow_redirect!
    assert_select "h1", "Counting finished"
    assert_match "Next, check the differences before stock changes.", response.body
    assert_select "a[href=?]", review_stock_count_path(count, **org), text: /Check the differences/
  end

  test "someone who can't approve sends the count for review instead" do
    member = create_user
    add_member(@org, member, "member")
    count = start_count
    sign_in member
    get stock_count_path(count, **org)
    assert_equal "Send for review? Counting stops until someone who approves counts looks at it.", css_select("form[data-count-done]").first["data-confirm-all"]

    post submit_stock_count_path(count, **org)
    follow_redirect!
    assert_select "h1", "Sent for review"
    assert_match "Someone who approves counts checks it before stock changes.", response.body
    assert_select "a", text: /Check the differences/, count: 0
  end

  test "review: plain words, the next step at the top, and every difference decided at once" do
    other = create_item(@org, name: "Tape")
    stock!(other, @shop, 5, actor: @owner)
    count = start_count
    count.lines.each { |line| line.update!(counted_quantity: line.item == @gloves ? 8 : 4, status: "counted", counted_at: Time.current) }
    count.refresh_progress!
    post submit_stock_count_path(count, **org)

    get review_stock_count_path(count, **org)
    assert_select "#next-step h2", "2 differences to decide"
    assert_select "#next-step button", "Use all counts"
    assert_select "a", text: "To decide (2)"
    assert_select "button", text: "Keep 10"
    assert_select "button", text: "Keep book", count: 0
    assert_no_match(/>Book</, response.body)

    post resolve_all_stock_count_lines_path(count, **org), params: { resolution: "adjust" }
    assert_redirected_to review_stock_count_path(count, **org)
    follow_redirect!
    assert_match "Using your count for 2 lines.", response.body
    assert_select "a", text: "Decided (2)"
    assert_select "#next-step h2", "Ready to update stock"
    assert_select "#next-step form[action=?]", complete_stock_count_path(count, **org)

    post complete_stock_count_path(count, **org)
    assert count.reload.completed?
    assert_equal 8, level(@gloves, @shop)
  end

  test "ticked lines can be decided together, and 1 line still needs a decision" do
    other = create_item(@org, name: "Tape")
    stock!(other, @shop, 5, actor: @owner)
    count = start_count
    count.lines.each { |line| line.update!(counted_quantity: 1, status: "counted", counted_at: Time.current) }
    count.refresh_progress!
    post submit_stock_count_path(count, **org)
    post resolve_all_stock_count_lines_path(count, **org), params: { resolution: "keep", line_ids: [ count.lines.find_by(item: @gloves).id ] }
    assert_equal "keep", count.lines.find_by(item: @gloves).resolution
    assert_nil count.lines.find_by(item: other).resolution
    get review_stock_count_path(count, **org)
    assert_match "1 line still needs a decision.", response.body
  end

  test "nobody is notified about a count they started or finished themselves" do
    member = create_user
    add_member(@org, member, "member")
    assert_difference -> { Notification.where(user: member).count }, 1 do
      assert_no_difference -> { Notification.where(user: @user).count } do
        start_count
      end
    end
    count = @org.stock_counts.last
    assert_no_difference -> { Notification.where(user: @user).count } do
      post submit_stock_count_path(count, **org)
    end
  end

  # ---- items ------------------------------------------------------------------

  test "a new item can come in cases, counted in cases, with the place used last" do
    van = create_location(@org, name: "Van 2", kind: "vehicle")
    get new_item_path(org)
    assert_select "input#initial_quantity[value]", count: 0, message: "empty, so typing 4 doesn't make 04"
    assert_select "input#initial_quantity[placeholder='0']"

    post items_path(org), params: { item: { name: "Tomatoes" }, initial_quantity: "4", location_id: van.id,
                                    pack_name: "Case", pack_quantity: "6", quantity_in_packs: "1", idempotency_key: SecureRandom.uuid }
    tomatoes = @org.items.find_by!(name: "Tomatoes")
    assert_equal 24, level(tomatoes, van)
    assert_equal [ [ "Case", 6 ] ], tomatoes.item_packs.map { |p| [ p.name, p.quantity ] }
    follow_redirect!
    assert_match "= 4 cases of 6", response.body

    get new_item_path(org)
    assert_select "select#location_id option[selected][value=?]", van.id.to_s
  end

  test "a pack needs a name and more than one in it" do
    post items_path(org), params: { item: { name: "Oil" }, initial_quantity: "2", location_id: @shop.id, pack_name: "Jug", pack_quantity: "1", idempotency_key: SecureRandom.uuid }
    assert_response :unprocessable_content
    assert_match "Say how many are in one jug (more than 1)", response.body
    assert_nil @org.items.find_by(name: "Oil")
  end

  test "a vendor can be added from the item form, and minimums show as plain numbers" do
    @gloves.update!(min_quantity: 6)
    patch item_path(@gloves, **org), params: { item: { name: "Gloves" }, new_vendor_name: "Johnstone Supply" }
    assert_equal "Johnstone Supply", @gloves.reload.vendor.name
    get edit_item_path(@gloves, **org)
    assert_select "input#item_min_quantity[value='6']"
  end

  test "duplicating one item opens a filled-in form instead of saving an empty copy" do
    assert_no_difference -> { @org.items.count } do
      post duplicate_item_path(@gloves, **org), params: { copies: 1 }
    end
    assert_redirected_to new_item_path(**org, from: @gloves.id)
    follow_redirect!
    assert_select "input#item_name[value='Gloves (copy)']"
    assert_select "input#initial_quantity"
  end

  test "an empty Low stock list says what makes an item low" do
    get items_path(**org, stock: "low")
    assert_match "Nothing is low", response.body
    assert_select "p", text: /1 item doesn't have a minimum yet/
  end

  test "a move says how many and from where, and an open count there is no reason to wait" do
    van = create_location(@org, name: "Van 2")
    start_count
    get new_transfer_path(**org, item_id: @gloves.id)
    assert_match "Gloves is being counted at Shop", response.body
    post transfers_path(**org, item_id: @gloves.id, from_location_id: @shop.id, to_location_id: van.id), params: { transfer: { quantity: "2" }, idempotency_key: SecureRandom.uuid }
    follow_redirect!
    assert_match "Moved 2 ea of Gloves from Shop to Van 2.", response.body
  end

  # ---- locations ----------------------------------------------------------------

  test "places get a type from their name, several can be added at once, and adding inside goes back to the parent" do
    post locations_path(org), params: { location: { name: "Van 1", kind: "building" }, kind_chosen: "" }
    assert_equal "vehicle", @org.locations.find_by!(name: "Van 1").kind

    post locations_path(org), params: { location: { name: "", kind: "area", parent_id: @shop.id }, names: "Shelf A1\nShelf A2\n\nCage", kind_chosen: "" }
    assert_redirected_to location_path(@shop, **org)
    assert_equal({ "Cage" => "bin", "Shelf A1" => "shelf", "Shelf A2" => "shelf" }, @shop.children.order(:name).to_h { |l| [ l.name, l.kind ] })

    post locations_path(org), params: { location: { name: "Bay 3", kind: "room", parent_id: @shop.id }, kind_chosen: "1" }
    assert_redirected_to location_path(@shop, **org)
    assert_equal "room", @org.locations.find_by!(name: "Bay 3").kind, "a type someone chose stays"
  end

  test "adding several is all or nothing" do
    create_location(@org, name: "Shelf A1", parent: @shop)
    assert_no_difference -> { @org.locations.count } do
      post locations_path(org), params: { location: { name: "", kind: "shelf", parent_id: @shop.id }, names: "Shelf A2\nShelf A1", kind_chosen: "1" }
    end
    assert_response :unprocessable_content
    assert_match "Nothing was added", response.body
  end

  # ---- people, settings, setup ------------------------------------------------------

  test "the invite form says what each role can and can't do, and expiry reads as a time" do
    get new_settings_invitation_path(org)
    assert_select "label span", text: /Can't see costs and value, approve counts/
    post settings_invitations_path(org), params: { invitation: { email: "dave@example.com", role_id: @org.role_for(:member).id } }
    get settings_members_path(org)
    assert_select "time", text: /\Ain (7|6) days\z/
    assert_no_match "&lt;time", response.body
  end

  test "the low stock report and Home point to ordering, or to switching purchase orders on" do
    @gloves.update!(min_quantity: 20)
    get report_path("low_stock", **org)
    assert_select "a[href=?]", settings_organization_path(**org, anchor: "features"), text: "Turn on purchase orders"
    @org.update!(features: %w[purchasing])
    get report_path("low_stock", **org)
    assert_select "a[href=?]", reorder_suggestions_path(org), text: /Order what's low/
  end

  test "reports leave out columns that are empty on screen, and say so" do
    get report_path("inventory_summary", **org)
    assert_match "Empty here, so left out: SKU", response.body
    assert_select "th", text: "SKU", count: 0
  end

  test "example places can be turned off, leaving the one place named after the business, and restaurants and facilities teams have a type of their own" do
    @user.memberships.destroy_all
    get new_organization_path
    assert_select "input[type=checkbox][name='organization[starter]'][checked]", count: 1 # on unless turned off (ADR-072)
    assert_select "label", text: /Restaurant or kitchen/
    post organizations_path, params: { organization: { name: "Fennel & Fig", use_case: "food_service", starter: "0", currency: "USD" } }
    created = Organization.find_by!(name: "Fennel & Fig")
    assert_equal [ "Fennel & Fig" ], created.locations.map(&:name)
    assert_empty created.categories
    assert_equal %w[lots], created.features
  end

  test "the signed-out footer doesn't name a made-up company" do
    sign_out @user
    get new_user_session_path
    assert_no_match "Your Company", response.body
    assert_select "a", text: "Create account"
  end
end
