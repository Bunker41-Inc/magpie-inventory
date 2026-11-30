import { Controller } from "@hotwired/stimulus"

// Native <dialog> sheets. showModal() provides focus trapping and Escape;
// focus returns to the opener on close.
export default class extends Controller {
  static targets = ["frame"]

  connect() {
    this.closeOnVisit = () => { if (this.element.open) this.element.close() }
    document.addEventListener("turbo:before-cache", this.closeOnVisit)
  }
  disconnect() { document.removeEventListener("turbo:before-cache", this.closeOnVisit) }

  open() {
    if (!this.element.open) {
      this.opener = document.activeElement
      this.element.showModal()
      this.element.querySelector("[autofocus]")?.focus()
    }
  }

  close() { this.element.close() }

  closed() {
    if (this.hasFrameTarget) this.frameTarget.innerHTML = ""
    this.opener?.focus?.({ preventScroll: true })
  }

  backdropClick(event) {
    if (event.target === this.element) this.element.close()
  }
}
