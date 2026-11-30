# Runs axe-core (Deque) in the system-test browser and reports violations.
# Rules: WCAG 2.0/2.1/2.2 A and AA plus axe's best practices. See
# docs/ACCESSIBILITY.md for what this does and doesn't cover.
module AccessibilityAudit
  AXE_SOURCE = File.read(File.join(Gem::Specification.find_by_name("axe-core-api").gem_dir, "node_modules/axe-core/axe.min.js"))
  TAGS = %w[wcag2a wcag2aa wcag21a wcag21aa wcag22aa best-practice].freeze

  # Violations on the current page: [{ "id", "impact", "help", "count", "nodes" => [{ "target", "summary" }] }].
  # `disable` turns off rules that don't apply to a state, e.g. target-size
  # while an open menu deliberately covers the controls behind it.
  def axe_violations(disable: [])
    page.has_no_css?("turbo-frame[busy], [aria-busy=true]", wait: 3)
    page.driver.browser.manage.timeouts.script_timeout = 30
    wait_for_animations
    page.execute_script(AXE_SOURCE) unless page.evaluate_script("typeof window.axe === 'object'")
    rules = disable.to_h { |id| [ id, { enabled: false } ] }
    result = page.evaluate_async_script(<<~JS, TAGS, rules)
      const done = arguments[arguments.length - 1]
      axe.run(document, { runOnly: { type: "tag", values: arguments[0] }, rules: arguments[1], resultTypes: ["violations"] })
        .then(r => done(r.violations.map(v => ({
          id: v.id, impact: v.impact, help: v.help, count: v.nodes.length,
          nodes: v.nodes.slice(0, 4).map(n => ({ target: n.target.join(" "), html: n.html.slice(0, 160), summary: n.failureSummary }))
        }))))
        .catch(e => done([{ id: "axe-error", impact: "critical", help: String(e), count: 1, nodes: [] }]))
    JS
    result
  end

  # Fade-ins (toasts, sheets) would otherwise be measured at partial opacity.
  # Infinite animations (spinners, skeletons) are ignored.
  def wait_for_animations
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1]
      const finite = document.getAnimations().filter(a => a.effect?.getComputedTiming().iterations !== Infinity)
      Promise.all(finite.map(a => a.finished.catch(() => null))).then(() => done(true))
    JS
  end

  # "label (2 elements): Form elements must have labels\n    #q  <input ...>"
  def format_violations(by_page)
    by_page.map do |where, violations|
      lines = violations.map do |v|
        nodes = v["nodes"].map { |n| "      #{n['target']}  #{n['html']}\n        #{n['summary'].to_s.lines.drop(1).map(&:strip).join(' | ')}" }
        "  [#{v['impact']}] #{v['id']} (#{v['count']}): #{v['help']}\n#{nodes.join("\n")}"
      end
      "#{where}\n#{lines.join("\n")}"
    end.join("\n\n")
  end

  def assert_accessible(where = page.current_path)
    violations = axe_violations
    assert violations.empty?, "Accessibility violations:\n#{format_violations(where => violations)}"
  end
end
