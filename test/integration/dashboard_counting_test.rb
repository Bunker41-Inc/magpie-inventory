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

  test "the dashboard leads with counting: under way, last finished, next scheduled" do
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
    assert_select "h2", text: "Counting"
    assert_select "a[href=?]", stock_count_path(current, **org), text: /Weekly shelf check/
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
    assert_select "a[href=?]", stock_count_path(current, **org), text: /Continue counting/
    assert_select "a.btn-primary", text: /Start a count/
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

  test "the magpie says what most needs doing, its gist on label tape" do
    sign_in @user
    get dashboard_path(org)
    assert_select ".label-tape", text: /All stocked/
    assert_match "Nothing is running low. Nice.", response.body

    item = @org.items.find_by!(name: "Gloves")
    item.update!(min_quantity: 5)
    get dashboard_path(org)
    assert_select ".label-tape", text: /1 low or out/
    assert_select "a[href=?]", items_path(stock: "at_risk", **org), text: "See what's low"

    count = start("Shelf check")
    get dashboard_path(org)
    assert_select ".label-tape", text: /0 of 1 counted/
    assert_select "p", text: /You're partway through Shelf check\./
    assert_select "a[href=?]", stock_count_path(count, **org), text: "Carry on counting"
  end
end
