import { Controller } from "@hotwired/stimulus"
export default class extends Controller {
  static targets = ["label"]
  show(event) {
    const label = this.element.closest("label")?.querySelector("[data-file-name-target='label']")
    if (label) label.textContent = event.target.files?.[0]?.name || ""
  }
}
