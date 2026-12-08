require "test_helper"

# Each business sees what it uses (ADR-062): reports, settings, help and retail tools shaped to the organization.
class BusinessFitTest < ActionDispatch::IntegrationTest
  def org(o = @org) = { script_name: "/o/#{o.slug}" }

  test "Reports lists six reports, then module reports only when the module is on (ADR-069)" do
    @org, @user, = setup_org(use_case: "trades", features: %w[checkouts])
    sign_in @user
    get reports_path(org)
    assert_select "section[aria-labelledby=reports-core] a.row-link", 6
    %w[inventory_summary valuation low_stock movements count_accuracy usage].each do |key|
      assert_select "section[aria-labelledby=reports-core] a[href=?]", report_path(key, **org)
    end
    assert_select "section[aria-labelledby=reports-modules] a[href=?]", report_path("checkouts", **org)
    assert_select "a[href=?]", report_path("purchase_orders", **org), count: 0, message: "purchase orders are off"
    assert_select "details summary", text: /More reports/, count: 0
    assert_select "a[href=?]", settings_audit_log_path(**org), text: "Settings › Security & audit"
    get report_path("purchase_orders", **org)
    assert_response :success, "still opens from a link or a saved view"
  end

  test "Settings comes in four groups, with a section menu on phones" do
    @org, @user, = setup_org
    sign_in @user
    get settings_tags_path(org)
    assert_select "nav[aria-label=Settings] details summary", text: /Section:\s*Tags/
    %w[Organization Team Items Data].each { |group| assert_select "nav[aria-label=Settings] p", text: group, minimum: 1 }
    assert_select "nav[aria-label=Settings] .hidden a[aria-current=page]", text: "Tags"
  end

  test "help shows the guides for the modules in use, and the crew screens their own first" do
    @org, @user, = setup_org(use_case: "cafe", features: %w[lots])
    sign_in @user
    get help_path(org)
    assert_select "a[href$='/help/lots-and-serials']", minimum: 1
    assert_select "a[href$='/help/checkouts']", count: 0, message: "check-outs are off"
    assert_select "a[href$='/help/setting-up']", minimum: 1

    crew = add_member(@org, nil, "crew")
    sign_in crew.user
    get help_path(org)
    assert_select "a[href$='/help/setting-up']", count: 0, message: "a managers' guide"
    assert_select "a[href$='/help/moving-from-sortly']", count: 0
    assert_select "a[href$='/help/crew-screens']", minimum: 1
    assert_select "section[id^=chapter-] h3", minimum: 1 do |headings|
      assert_equal "Frontline staff", headings.first.text.strip, "their chapter first"
    end
    get help_article_path("setting-up", **org)
    assert_response :success, "any guide still opens from a link"

    sign_out :user
    get help_path
    assert_select "a[href$='/help/checkouts']", minimum: 1, message: "the public help lists every guide"
  end

  test "till sales imports and sizes and colours are offered where the business sells over a counter" do
    parts, owner, = setup_org(use_case: "trades")
    sign_in owner
    get imports_path(org(parts))
    assert_select "a", text: "Import sales", count: 0
    get new_import_path(org(parts))
    assert_select "input[name=kind]", count: 0, message: "no Sales or usage choice"
    get new_import_path(**org(parts), kind: "sales")
    assert_select "input[name=kind][value=sales][checked]", message: "still a link away"
    get new_item_path(org(parts))
    assert_select "a[href*='/products/new'], a[href*='item_groups/new']", count: 0
    get new_kit_path(org(parts))
    assert_select "input[placeholder*='Brake job']", message: "a kit example in a trade's words"

    shop, shop_owner, = setup_org(use_case: "apparel")
    sign_in shop_owner
    get imports_path(org(shop))
    assert_select "a[href=?]", new_import_path(**org(shop), kind: "sales"), text: "Import sales"
    get new_import_path(org(shop))
    assert_select "input[name=kind][value=items][checked]"
    assert_select "input[name=kind][value=sales]"
    get new_item_path(org(shop))
    assert_select "a", text: /Comes in sizes or colours/
  end

  test "Archived items is for people who manage items" do
    @org, @user, = setup_org(use_case: "cafe")
    sign_in @user
    get items_path(org)
    assert_select "a", text: "Archived items"
    sign_in add_member(@org, nil, "crew").user
    get items_path(org)
    assert_select "a", text: "Archived items", count: 0
  end
end
