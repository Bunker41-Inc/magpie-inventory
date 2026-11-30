require "test_helper"

# Browsers silently ignore a <form> nested inside another <form>, so its
# buttons submit the outer form instead. Scan the raw HTML of the main screens.
class HtmlStructureTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: Organization::FEATURES.keys)
    @loc = create_location(@org, name: "Main")
    @item = create_item(@org, name: "Thing")
    stock!(@item, @loc, 5, actor: @owner)
    vendor = @org.vendors.create!(name: "V")
    @po = @org.purchase_orders.create!(vendor:).tap { |po| po.lines.create!(organization: @org, item: @item, quantity_ordered: 1, unit_cost: 1) }
    @count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    Counts::RecordEntry.call(count: @count, actor: @owner, client_uuid: "x", line: @count.lines.first, quantity: 3)
    Counts::Workflow.submit!(count: @count, actor: @owner)
    @list = @org.pick_lists.create!(name: "PL").tap { |l| l.lines.create!(item: @item, location: @loc, quantity_requested: 1) }
    sign_in @user
  end

  def assert_no_nested_forms(html, path)
    depth = 0
    html.scan(%r{<(/?)form\b}i) do |closing,|
      if closing.empty?
        depth += 1
        assert_equal 1, depth, "nested <form> on #{path}"
      else
        depth -= 1
      end
    end
  end

  test "main screens have no nested forms" do
    o = "/o/#{@org.slug}"
    [ "/", "/items", "/items?view=grid", "/items/#{@item.id}", "/items/#{@item.id}/edit", "/items/new", "/locations/#{@loc.id}",
      "/counts/#{@count.id}/review?filter=all", "/purchase_orders/#{@po.id}", "/pick_lists/#{@list.id}", "/settings/members", "/settings/tags",
      "/settings/organization", "/settings/developers", "/notifications" ].each do |path|
      get o + path
      assert_response :success, path
      assert_no_nested_forms(response.body, path)
    end
    get "/account/security"
    assert_no_nested_forms(response.body, "/account/security")
  end
end
