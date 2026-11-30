import { Controller } from "@hotwired/stimulus"

// Ticking rows for a bulk action. Disabled checkboxes (rows the person can't
// act on) are skipped by "select all". The optional `all` target is kept in
// step: checked when every row is ticked, mixed when some are.
export default class extends Controller {
  static targets = ["checkbox", "bar", "count", "all"]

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

  get enabled() {
    return this.checkboxTargets.filter(cb => !cb.disabled)
  }
}
