import { Controller } from "@hotwired/stimulus"

// Ticking rows for a bulk action. Disabled checkboxes (rows the person can't
// act on) are skipped by "select all", and so are hidden ones (the item list
// has a phone list and a table, one hidden at a time). The optional `all`
// target is kept in step: checked when every row is ticked, mixed when some
// are. On phones, Select shows the rows' tick boxes (toggleSelecting).
export default class extends Controller {
  static targets = ["checkbox", "bar", "count", "all", "selectButton", "hint"]

  // Rows can start ticked (reorder suggestions): show that from the start.
  connect() { this.update() }

  toggleAll(event) {
    this.enabled.forEach(cb => { cb.checked = event.target.checked })
    this.update()
  }

  update() {
    const enabled = this.enabled
    const selected = enabled.filter(cb => cb.checked).length
    if (this.hasBarTarget) this.barTarget.hidden = selected === 0
    if (this.hasCountTarget) this.countTarget.textContent = selected
    this.allTargets.forEach(all => {
      all.checked = selected > 0 && selected === enabled.length
      all.indeterminate = selected > 0 && selected < enabled.length
    })
  }

  // Select mode on phones: tick boxes on each row; Done clears them.
  toggleSelecting() {
    const on = !this.element.hasAttribute("data-selecting")
    this.element.toggleAttribute("data-selecting", on)
    if (!on) this.checkboxTargets.forEach(cb => { cb.checked = false })
    this.selectButtonTargets.forEach(button => { button.textContent = on ? "Done" : "Select"; button.setAttribute("aria-pressed", String(on)) })
    this.hintTargets.forEach(hint => { hint.hidden = !on })
    this.update()
  }

  // Print labels for the ticked rows.
  labels(event) {
    const url = new URL(event.currentTarget.dataset.url, window.location.origin)
    this.enabled.filter(cb => cb.checked).forEach(cb => url.searchParams.append(cb.name, cb.value))
    window.Turbo ? window.Turbo.visit(url.toString()) : (window.location.href = url.toString())
  }

    get enabled() {
    return this.checkboxTargets.filter(cb => !cb.disabled && cb.getClientRects().length > 0)
  }
}
