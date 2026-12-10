require_relative "accessibility_test_case"

# The crew screens (ADR-033) at 320 px. The audit itself: accessibility_test_case.rb.
class AccessibilityCrewTest < AccessibilityTestCase
  # Crew screens (ADR-033) at the smallest phone width: everything a crew
  # member can reach, with the waste form open on an item.
  test "crew screens pass axe and reflow at 320px" do
    crew = create_user(name: "Casey Crew")
    add_member(@org, crew, "crew")
    plain = @org.items.active.where(serialized: false, track_lots: false).first
    logout(:user)
    sign_in_as crew
    viewport(320, 800)
    overflowing = []
    findings, visited = crawl(in_org(@org, "/"), extra: [ in_org(@org, "/waste?item_id=#{plain.id}"), in_org(@org, "/deliveries") ]) do |key|
      overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
      overflowing << "#{key} (#{overflow}px)" if overflow.positive?
    end
    report("crew", findings, visited)
    assert_includes visited.keys, "/o/:org/waste"
    assert_operator visited.size, :>=, 15
    assert findings.empty?, "Accessibility violations on #{findings.size} of #{visited.size} pages:\n#{format_violations(findings)}"
    assert overflowing.empty?, "Horizontal scrolling at 320px (WCAG 1.4.10): #{overflowing.join(', ')}"
  ensure
    reset_viewport
  end
end
