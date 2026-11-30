import { Controller } from "@hotwired/stimulus"

// Enhances <details> menus: closes on outside click, Escape, and navigation.
export default class extends Controller {
  connect() {
    this.closeOnVisit = () => this.close()
    document.addEventListener("turbo:before-cache", this.closeOnVisit)
  }
  disconnect() { document.removeEventListener("turbo:before-cache", this.closeOnVisit) }

  closeOnOutside(event) {
    if (this.element.open && !this.element.contains(event.target)) this.close()
  }

  close() {
    if (!this.element.open) return
    this.element.open = false
    this.element.querySelector("summary")?.focus({ preventScroll: true })
  }
}
