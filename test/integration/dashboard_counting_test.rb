require "test_helper"

class DashboardCountingTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    stock!(create_item(@org, name: "Gloves"), @shelf, 3, actor: @owner)
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def start(name)
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", name:)
    form.save
    form.count
  end

  test "Home leads with counting; how counting is going lives on Counts" do
    done = start("Spring count")
    Counts::RecordEntry.call(count: done, actor: @owner, client_uuid: "a", line: done.lines.first, quantity: "3", mode: "set")
    Counts::Workflow.submit!(count: done, actor: @owner)
    Counts::Complete.call(count: done.reload, actor: @owner)
    stock!(create_item(@org, name: "Tape"), @shelf, 2, actor: @owner) # arrived after the count: never counted
    current = start("Weekly shelf check")
    @org.count_templates.create!(name: "Monday cycle", frequency: "weekly", interval: 1, next_run_on: Date.current + 2, created_by: @user)

    sign_in @user
    get dashboard_path(org)
    assert_select "#first-count", count: 0, text: nil
    assert_select "a[href=?]", stock_count_path(current, **org), text: /Continue counting/
    assert_select "a.btn-primary", text: /Start a count/, count: 0, message: "the Count button starts or carries on; the header doesn't repeat it"
    assert_select "#count-freshness", count: 0
    assert_select "h2", text: "Recent activity", count: 0

    get stock_counts_path(org)
    assert_select "h2", text: "How counting is going"
    assert_select "a", text: /Last count: Spring count/
    assert_select "a", text: /100% accurate/
    assert_select "#count-freshness" do
      assert_select "h3", "Count freshness"
      assert_select "a[href=?]", items_path(counted: "7", **org), text: /In the last 7 days\s*1/
      assert_select "a[href=?]", items_path(counted: "never", **org), text: /Never counted\s*1/
      assert_select "p", text: /1 item with stock somewhere that hasn't been counted in 90 days, or ever/
      assert_select "form[action=?]", stock_counts_path(**org)
      assert_select "input[name='stock_count[scope_kind]'][value=not_counted]"
    end
    assert_select "a", text: /Next: Monday cycle/
  end

  test "counters see the counts they can work on, without manager actions" do
    current = start("Back room")
    counter_role = @org.roles.create!(name: "Counter", permissions: %w[counts.perform])
    counter = create_user
    @org.memberships.create!(user: counter, role: counter_role)

    sign_in counter
    get dashboard_path(org)
    assert_select "a[href=?]", stock_count_path(current, **org), text: /Continue counting/
    assert_select "a", text: /Start a count/, count: 0
    assert_select "#first-count", count: 0
  end

  test "Needs you: what's waiting on this person, with how long it has waited, and the magpie says how many" do
    sign_in @user
    get dashboard_path(org)
    assert_select "#needs-you"
    # No minimums yet, so nothing can be low: not "Nice", and the health card offers to set some instead of a 0% ring.
    assert_match "Nothing needs you right now, but nothing can show as low until items have minimums.", response.body
    assert_select "section[aria-labelledby=stock-health] a[href=?]", items_path(stock: "no_min", **org), text: /Set minimums/
    assert_select "section[aria-labelledby=stock-health]", text: /healthy/, count: 0

    @org.items.find_by!(name: "Gloves").update!(min_quantity: 5)
    count = start("Shelf check")
    count.update_columns(started_at: 10.days.ago)
    @org.update!(features: @org.features | %w[purchasing checkouts])
    vendor = @org.vendors.create!(name: "Acme Supply")
    po = @org.purchase_orders.create!(vendor:, status: "ordered", expected_on: Date.current - 3)
    po.lines.create!(item: @org.items.find_by!(name: "Gloves"), quantity_ordered: 1, unit_cost: 1) # 3 + 1 is still at or below 5

    get dashboard_path(org)
    assert_match "Three things need you.", response.body
    assert_select "#needs-you ~ ul li, .card ul li a", minimum: 3
    assert_select "a[href=?]", stock_count_path(count, **org), text: /Shelf check is still open\s*Started 10 days ago · 0 of 1 counted/
    assert_select "a[href=?]", purchase_orders_path(status: "late", **org), text: /1 delivery is late\s*#{po.reference} from Acme Supply was expected/
    assert_select "a[href=?]", items_path(stock: "at_risk", **org), text: /1 low/

    get purchase_orders_path(status: "late", **org)
    assert_select "a[href=?]", purchase_order_path(po, **org), text: /expected .*, late/
  end
end
