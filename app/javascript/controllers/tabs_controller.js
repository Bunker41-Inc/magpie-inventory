import { Controller } from "@hotwired/stimulus"

// Tabs (the public site's product tour, ADR-038), following the ARIA tabs
// pattern: arrow keys, Home and End move between tabs and show their panel.
// Without the script every panel shows, one under the other, and the tab
// list stays hidden, so nothing depends on it.
export default class extends Controller {
  static targets = ["list", "tab", "panel"]

  connect() {
    this.listTarget.hidden = false
    const selected = this.tabTargets.findIndex((tab) => tab.getAttribute("aria-selected") === "true")
    this.select(Math.max(selected, 0), { focus: false })
  }

  show(event) {
    this.select(this.tabTargets.indexOf(event.currentTarget), { focus: false })
  }

  key(event) {
    const count = this.tabTargets.length
    const current = this.tabTargets.indexOf(event.currentTarget)
    const next = { ArrowRight: current + 1, ArrowDown: current + 1, ArrowLeft: current - 1, ArrowUp: current - 1, Home: 0, End: count - 1 }[event.key]
    if (next === undefined) return
    event.preventDefault()
    this.select((next + count) % count, { focus: true })
  }

  select(index, { focus }) {
    this.tabTargets.forEach((tab, i) => {
      const on = i === index
      tab.setAttribute("aria-selected", on ? "true" : "false")
      tab.tabIndex = on ? 0 : -1
      if (on && focus) tab.focus()
    })
    this.panelTargets.forEach((panel, i) => { panel.hidden = i !== index })
  }
}
