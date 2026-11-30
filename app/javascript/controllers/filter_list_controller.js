import { Controller } from "@hotwired/stimulus"

// A long list of checkboxes with a box to narrow it down (locations on the
// count and schedule forms) and a count of what's ticked.
export default class extends Controller {
  static targets = ["query", "item", "count"]

  connect() { this.update() }

  filter() {
    const words = this.queryTarget.value.toLowerCase().split(/\s+/).filter(Boolean)
    this.itemTargets.forEach(item => {
      const text = item.textContent.toLowerCase()
      item.hidden = !words.every(word => text.includes(word))
    })
  }

  update() {
    if (!this.hasCountTarget) return
    const ticked = this.itemTargets.filter(item => item.querySelector("input:checked")).length
    this.countTarget.textContent = ticked ? `${ticked} selected` : ""
  }
}
