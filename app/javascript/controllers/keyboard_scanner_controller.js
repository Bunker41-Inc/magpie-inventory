import { Controller } from "@hotwired/stimulus"

// Recognizes USB/Bluetooth barcode scanners that act as keyboards: a burst of
// characters typed far faster than a person can, ending in Enter or Tab.
// When focus is in an editable field the scanner types into it normally;
// otherwise the burst is turned into a scan for the current page's mode
// (<body data-scan-mode="count"> etc., default "lookup").
const MAX_INTERVAL_MS = 45
const MIN_LENGTH = 4

export default class extends Controller {
  connect() { this.reset() }

  capture(event) {
    if (event.defaultPrevented || event.metaKey || event.ctrlKey || event.altKey) return
    if (this.isEditable(event.target)) { this.reset(); return }

    const now = performance.now()
    if (now - this.lastAt > MAX_INTERVAL_MS * 3) this.reset()

    if (event.key === "Enter" || event.key === "Tab") {
      if (this.buffer.length >= MIN_LENGTH && this.fast()) {
        event.preventDefault()
        const mode = document.querySelector("[data-scan-mode]")?.dataset.scanMode || "lookup"
        window.dispatchEvent(new CustomEvent("scanner:external", { detail: { code: this.buffer, mode } }))
      }
      this.reset()
      return
    }
    if (event.key.length !== 1) return

    if (this.buffer.length > 0) this.intervals.push(now - this.lastAt)
    this.buffer += event.key
    this.lastAt = now
  }

  fast() {
    if (this.intervals.length === 0) return false
    const average = this.intervals.reduce((a, b) => a + b, 0) / this.intervals.length
    return average < MAX_INTERVAL_MS
  }

  isEditable(element) {
    return element?.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(element?.tagName)
  }

  reset() {
    this.buffer = ""
    this.intervals = []
    this.lastAt = 0
  }
}
