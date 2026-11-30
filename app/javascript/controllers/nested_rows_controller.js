import { Controller } from "@hotwired/stimulus"

// Adds and removes nested line rows (purchase orders, pick lists).
// The <template> contains one row with NEW_RECORD as the index placeholder.
export default class extends Controller {
  static targets = ["template", "container"]

  add(event) {
    event.preventDefault()
    const html = this.templateTarget.innerHTML.replace(/NEW_RECORD/g, String(Date.now()))
    this.containerTarget.insertAdjacentHTML("beforeend", html)
    this.containerTarget.lastElementChild?.querySelector("select, input")?.focus()
  }

  remove(event) {
    event.preventDefault()
    const row = event.target.closest("[data-nested-row]")
    const destroy = row.querySelector("input[name*='_destroy']")
    if (destroy && row.dataset.persisted === "true") {
      destroy.value = "1"
      row.hidden = true
    } else {
      row.remove()
    }
  }
}
