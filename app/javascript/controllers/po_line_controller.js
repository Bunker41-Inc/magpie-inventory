import { Controller } from "@hotwired/stimulus"

// A purchase order line: choosing an item fills in its ordering pack size
// (ADR-026), unless someone has already typed a size on this line.
export default class extends Controller {
  static targets = ["units"]

  // From the item picker (item-picker:change).
  itemChanged(event) {
    if (!this.hasUnitsTarget || this.unitsTarget.dataset.typed === "true") return
    this.unitsTarget.value = event.detail?.item?.pack || "1"
  }

  typed() { this.unitsTarget.dataset.typed = "true" }
}
