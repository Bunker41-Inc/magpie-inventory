require_relative "accessibility_test_case"

# Every screen again at phone width in dark mode, with a reflow check at 320 px. The audit itself: accessibility_test_case.rb.
class AccessibilityPhoneDarkTest < AccessibilityTestCase
  test "phone width in dark mode: every screen passes axe and reflows at 320px" do
    @user.update!(preferences: @user.preferences.merge("theme" => "dark"))
    viewport(320, 800)
    overflowing = []
    findings, visited = crawl(in_org(@org, "/"), extra: [ "/account", in_org(@org, "/counts/#{@review_count.id}/review?filter=all"),
                                                       in_org(@org, "/notifications?tab=attention&group=#{@alert_group.key}"),
                                                       in_org(@org, "/scan") ]) do |key|
      overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
      overflowing << "#{key} (#{overflow}px)" if overflow.positive?
    end
    report("phone-dark", findings, visited)
    assert_includes visited.keys, "/o/:org/scan"
    assert_operator visited.size, :>=, 90
    assert findings.empty?, "Accessibility violations on #{findings.size} of #{visited.size} pages:\n#{format_violations(findings)}"
    assert overflowing.empty?, "Horizontal scrolling at 320px (WCAG 1.4.10): #{overflowing.join(', ')}"
  ensure
    reset_viewport
  end
end
