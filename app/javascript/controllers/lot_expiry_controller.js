import { Controller } from "@hotwired/stimulus"

// A new lot of an item that keeps track of expiry dates needs its date (ADR-075); a lot already on the item (one of
// the datalist's numbers) has one, so it doesn't.
export default class extends Controller {
  static targets = ["number", "date"]
  static values = { needed: Boolean }

  connect() { this.check() }

  check() {
    if (!this.hasNumberTarget || !this.hasDateTarget || !this.neededValue) return
    const list = this.numberTarget.list
    const typed = this.numberTarget.value.trim().toLowerCase()
    const known = [...(list?.options || [])].some(option => option.value.toLowerCase() === typed)
    this.dateTarget.required = !known
  }
}
