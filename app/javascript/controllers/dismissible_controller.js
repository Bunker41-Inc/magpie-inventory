import { Controller } from "@hotwired/stimulus"

// A notice someone can put away for the rest of this browser session (the
// email-confirmation banner: on a phone it pushed Save buttons under the tab
// bar on every page). Storage can be unavailable; then it just closes.
export default class extends Controller {
  static values = { key: String }

  connect() {
    try { if (sessionStorage.getItem(this.storageKey)) this.element.hidden = true } catch {}
  }

  dismiss() {
    this.element.hidden = true
    try { sessionStorage.setItem(this.storageKey, "1") } catch {}
  }

  get storageKey() { return `dismissed:${this.keyValue}` }
}
