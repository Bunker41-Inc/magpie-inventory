require_relative "accessibility_test_case"

# Every screen reachable by following links from the dashboard, desktop width, light. The audit itself: accessibility_test_case.rb.
class AccessibilityTest < AccessibilityTestCase
  test "every screen reachable from the app passes axe" do
    findings, visited = crawl(in_org(@org, "/"), extra: [ in_org(@org, "/items/#{@item.id}/history"), "/account", "/organizations/new",
                                                       in_org(@org, "/counts/#{@review_count.id}/review?filter=all"),
                                                       in_org(@org, "/purchase_orders/#{@short_po.id}"), in_org(@org, "/counts/#{@done_count.id}/order"),
                                                       "/invitations/#{@invitation_token}", "/support", in_org(@org, "/more"),
                                                       in_org(@org, "/use"), in_org(@org, "/use?kit_id=#{@kit.id}"), in_org(@org, "/restock"), in_org(@org, "/kits"),
                                                       in_org(@org, "/products/#{@group.id}"), in_org(@org, "/products/#{@group.id}?stock=1"),
                                                       in_org(@org, "/imports/#{@sales.id}"), in_org(@org, "/waste"),
                                                       in_org(@org, "/imports/#{@stock_import.id}"), "/join/#{@invite_link.token}",
                                                       in_org(@org, "/notifications?tab=attention&group=#{@alert_group.key}"),
                                                       in_org(@org, "/notifications?tab=attention&cleared=today"), in_org(@org, "/scan") ])
    report("crawl", findings, visited)
    assert_includes visited.keys, "/o/:org/scan" # no link leads there: the tab bar's Scan button does
    assert_operator visited.size, :>=, 90, "the crawl should reach most screens (reached #{visited.size})"
    assert findings.empty?, "Accessibility violations on #{findings.size} of #{visited.size} pages:\n#{format_violations(findings)}"
  end
end
