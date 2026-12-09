import { Controller } from "@hotwired/stimulus"

// The shopping list (ADR-080): what's ticked and any amount changed are kept on this device (localStorage, under key:
// the person and organization), so leaving the app in the shop and coming back keeps the basket. Cleared once what was
// bought has been added (clear), and when someone else signs in on the device (lib/pwa.js). "Add what I bought" says how
// many are ticked.
export default class extends Controller {
  static targets = ["tick", "amount", "submit", "line"]
  static values = { key: String, clear: Boolean }

  connect() {
    if (!this.clearValue) this.restore()
    this.label()
  }

  // Once what was bought has been added. The page is refreshed in place (Turbo's morph), so this controller stays
  // connected and hears it here.
  clearValueChanged(clear) {
    if (!clear) return
    this.forget()
    this.label()
  }

  // What the server drew wins when it was sent back with a problem (a field already ticked or filled in).
  restore() {
    const kept = this.read()
    if (!kept || this.tickTargets.some(tick => tick.checked)) return
    for (const tick of this.tickTargets) tick.checked = (kept.ticked || []).includes(tick.value)
    for (const field of this.amountTargets) if (kept.values?.[field.name] !== undefined) field.value = kept.values[field.name]
  }

  save() {
    const values = {}
    for (const field of this.amountTargets) if (field.value !== field.defaultValue) values[field.name] = field.value
    const ticked = this.tickTargets.filter(tick => tick.checked).map(tick => tick.value)
    try {
      if (ticked.length || Object.keys(values).length) localStorage.setItem(this.keyValue, JSON.stringify({ ticked, values, at: Date.now() }))
      else localStorage.removeItem(this.keyValue)
    } catch { /* private browsing: the ticks last as long as the page */ }
    this.label()
  }

  label() {
    if (!this.hasSubmitTarget) return
    const count = this.tickTargets.filter(tick => tick.checked).length
    this.submitTarget.textContent = count ? `Add what I bought (${count})` : "Add what I bought"
  }

  read() {
    try { return JSON.parse(localStorage.getItem(this.keyValue) || "null") } catch { return null }
  }

  forget() {
    try { localStorage.removeItem(this.keyValue) } catch { /* nothing kept */ }
  }
}
