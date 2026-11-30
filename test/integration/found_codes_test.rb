require "test_helper"

class FoundCodesIntegrationTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything")
    form.save
    @count = form.count
    Counts::RecordEntry.call(count: @count, actor: @owner, client_uuid: "u1", code: "NEW-9", quantity: 4, location: @shelf, source: "scan")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "the counting screen and the panel offer to name a found code; naming it counts it" do
    get stock_count_path(@count, **org)
    assert_select "turbo-frame#found-codes" do
      assert_select "h2", text: /New codes found/
      assert_select "input[name=name][aria-label='Name for NEW-9']"
    end
    get stock_count_found_codes_path(@count, **org)
    assert_select "turbo-frame#found-codes input[name=code][value='NEW-9']"

    post create_item_stock_count_found_codes_path(@count, **org), params: { code: "NEW-9", name: "Wing nuts" },
                                                                    headers: { "Referer" => stock_count_url(@count, **org) }
    assert_redirected_to stock_count_url(@count, **org)
    assert_equal "Added Wing nuts and counted 4 ea.", flash[:notice]
    assert_equal 4, @count.lines.sole.counted_quantity

    post create_item_stock_count_found_codes_path(@count, **org), params: { code: "NEW-9", name: "Again" }
    assert_match "already handled", flash[:alert]
  end

  test "people who can't add items see found codes but can't name them; other organizations can't reach them" do
    counter_role = @org.roles.create!(name: "Counter", permissions: %w[counts.perform])
    counter = create_user
    @org.memberships.create!(user: counter, role: counter_role)
    sign_in counter
    get stock_count_path(@count, **org)
    assert_select "turbo-frame#found-codes", text: /Someone who can add items will name them/
    assert_select "turbo-frame#found-codes form", count: 0
    post create_item_stock_count_found_codes_path(@count, **org), params: { code: "NEW-9", name: "Sneaky" }
    assert_response :see_other
    assert_not @org.items.exists?(name: "Sneaky")

    other_org, other_user, = setup_org
    sign_in other_user
    get stock_count_found_codes_path(@count, script_name: "/o/#{other_org.slug}")
    assert_response :not_found
  end

  test "plan limits and validation problems come back as messages" do
    small = Plan.new(key: "default", name: "Tiny", stripe_price_id: nil, limits: { "items" => 0 }, features: "all", api: true)
    original = Plan.method(:all)
    Plan.define_singleton_method(:all) { [ small ] }
    post create_item_stock_count_found_codes_path(@count, **org), params: { code: "NEW-9", name: "Over the limit" }
    assert_match "Your plan allows 0 items", flash[:alert]
    assert @count.unknown_scans.sole.open?, "the code stays waiting with its count"
  ensure
    Plan.define_singleton_method(:all, original)
  end
end
