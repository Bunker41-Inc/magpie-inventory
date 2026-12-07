require "test_helper"

# Every site at once and move before you buy (ADR-027).
class SitesTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @warehouse = create_location(@org, name: "Warehouse")
    @aisle = create_location(@org, name: "Aisle 1", parent: @warehouse, kind: "aisle")
    @north = create_location(@org, name: "North store", kind: "store")
    @van = create_location(@org, name: "Van 3", kind: "vehicle")
    @gloves = create_item(@org, name: "Gloves", cost: "2")
    @tape = create_item(@org, name: "Tape")
    stock!(@gloves, @aisle, 50, actor: @owner)
    stock!(@gloves, @north, 2, actor: @owner)
    stock!(@tape, @van, 4, actor: @owner)
    @org.reorder_levels.create!(item: @gloves, location: @north, min_quantity: 10)
    @org.reorder_levels.create!(item: @tape, location: @van, min_quantity: 0)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "an item low against its own minimum shows as low here too, with the same totals as Home" do
    @tape.update!(min_quantity: 10) # 4 on hand everywhere
    get sites_path(org)
    assert_select "p", text: /Across every site, 2 low and 0 out of stock/
    assert_select "#site-stock tbody tr", text: /Tape.*4 ea\s+Low · min 10/m
    get sites_path(state: "low", **org)
    assert_select "tbody th[scope=row]", text: "Tape"

    get dashboard_path(org)
    assert_select "a[href$='/items?stock=low']", text: /Low\s+2/
  end

  test "each site side by side, including what's inside it, with what's low where" do
    get sites_path(org)
    assert_response :success
    assert_select "ul[aria-label=Sites] > li", 3
    assert_select "ul[aria-label=Sites] > li", text: /North store.*1 item in stock · \$4\.00.*1 low/m
    assert_select "ul[aria-label=Sites] > li", text: /Warehouse.*1 item in stock · \$100\.00.*No minimums here.*Compare inside/m, message: "no green all-clear where nothing is measured"
    assert_select "ul[aria-label=Sites] > li", text: /Van 3.*Nothing below a minimum/m
    assert_select "table th[scope=col]", text: "Warehouse"
    assert_select "#site-stock tbody tr", 2
    assert_select "#site-stock tbody tr:first-child", text: /Gloves\s+2\s+Low · min 10\s+–\s+50\s+52 ea/m, message: "the aisle's stock counts for the warehouse"

    get sites_path(state: "low", **org)
    assert_select "#site-stock tbody tr", 1
    get sites_path(q: "tape", **org)
    assert_select "tbody th[scope=row]", text: "Tape"

    get sites_path(within: @warehouse.id, **org)
    assert_select "nav[aria-label=Breadcrumb]", text: /Every site\s+Warehouse/
    assert_select "table th[scope=col]", text: "Aisle 1"
    get sites_path(within: @aisle.id, **org)
    assert_redirected_to location_path(@aisle, **org), "nothing inside to compare"
  end

  test "move before you buy: the suggested move is made from the page, once" do
    get sites_path(org)
    assert_select "#move-suggestions tbody tr", 1
    assert_select "#move-suggestions tbody tr", text: /Gloves\s+8 ea\s+Warehouse › Aisle 1\s+North store/m
    key = "#{@gloves.id}-#{@aisle.id}-#{@north.id}-"

    post suggested_transfers_path(org), params: { moves: [ key ], idempotency_key: "k1" }
    assert_redirected_to sites_path(org)
    assert_equal "Made 1 move.", flash[:notice]
    assert_equal [ 42, 10 ], [ level(@gloves, @aisle), level(@gloves, @north) ]
    transaction = @org.stock_transactions.order(:id).last
    assert_equal [ "transfer", "Moved to cover the minimum at North store" ], [ transaction.kind, transaction.note ]

    post suggested_transfers_path(org), params: { moves: [ key ], idempotency_key: "k2", return_to: "reorder" }
    assert_redirected_to reorder_suggestions_path(org)
    assert_match "Nothing was moved", flash[:alert]
    assert_equal 10, level(@gloves, @north)
  end

  test "people who can't move stock see the moves but can't make them; restricted people see only their sites" do
    viewer = add_member(@org, nil, "viewer")
    sign_in viewer.user
    get sites_path(org)
    assert_select "#move-suggestions input[type=checkbox][disabled]", 1
    assert_select "#move-suggestions", text: /Ask someone who can move stock/
    assert_select "ul[aria-label=Sites] > li", text: /\$/, count: 0, message: "no cost permission, no value"
    post suggested_transfers_path(org), params: { moves: [ "x" ], idempotency_key: "k" }
    assert_equal "You don't have permission to do that", flash[:alert]

    north_only = add_member(@org, nil, "manager", locations: [ @north, @van ])
    sign_in north_only.user
    get sites_path(org)
    assert_select "ul[aria-label=Sites] > li", 2
    assert_select "table th[scope=col]", text: "Warehouse", count: 0
    assert_select "#move-suggestions", 0, "the warehouse isn't theirs to take from"
    get sites_path(within: @warehouse.id, **org)
    assert_response :not_found
  end
end
