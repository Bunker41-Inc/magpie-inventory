import { Controller } from "@hotwired/stimulus"
import { scanFeedback } from "lib/feedback"

// A barcode box's scan button (ADR-083): the item page's Add a barcode, the item form's Barcode and the one drawn
// offline. It opens the scanner head under the box (shared/_capture_scanner, mode "capture"); one press of SCAN reads
// one code into the box, as typing it and leaving the box would (input, then change), and the head is put away again.
// Amber, and still open, when nothing was read. In an older app the head opens its full-screen scanner instead, and the
// code it hands back comes here the same way.
const PUT_AWAY_MS = 450 // green for a moment before the head goes
const OPENS_MS = 280 // the head's window growing to full height (.head-window's transition)

// How much of the bottom of the screen is covered: the tab bar, and a form's buttons pinned above it (sticky, with a
// bottom), so the head can be brought up clear of them.
function bottomCover() {
  let top = window.innerHeight
  for (const element of document.querySelectorAll("nav[aria-label='Primary'], .sticky")) {
    if (!element.getClientRects().length) continue
    const style = getComputedStyle(element)
    const bottom = parseFloat(style.bottom)
    if (style.position === "fixed" && element.getBoundingClientRect().bottom >= window.innerHeight - 1) top = Math.min(top, element.getBoundingClientRect().top)
    else if (style.position === "sticky" && !Number.isNaN(bottom)) top = Math.min(top, window.innerHeight - bottom - element.offsetHeight)
  }
  return Math.max(0, window.innerHeight - top)
}

export default class extends Controller {
  static targets = ["field", "scanner", "button", "status"]

  disconnect() {
    clearTimeout(this.putAwayTimer)
    clearTimeout(this.inViewTimer)
  }

  get head() {
    const element = this.scannerTarget.querySelector("[data-controller~='scan-head']")
    return element && this.application.getControllerForElementAndIdentifier(element, "scan-head")
  }

  // The scan button: the head, opened, or put away when it's out.
  toggle(event) {
    event?.preventDefault()
    const head = this.head
    if (!head) return
    if (!this.scannerTarget.hidden) return this.putAway()
    clearTimeout(this.putAwayTimer)
    if (head.oldApp) return head.open() // the app's full-screen scanner; nothing to show here
    this.scannerTarget.hidden = false
    this.expanded(true)
    head.open()
    clearTimeout(this.inViewTimer)
    this.inViewTimer = setTimeout(() => this.keepInView(), OPENS_MS)
  }

  // The box and its open head, SCAN too, in view: a barcode box low on a long form opens under the form's pinned
  // buttons and the tab bar otherwise.
  keepInView() {
    if (this.scannerTarget.hidden || !this.element.offsetParent) return
    this.element.style.scrollMarginBottom = `${bottomCover() + 16}px`
    this.element.scrollIntoView({ block: "nearest", behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" })
  }

  // A code from this box's head: into the box.
  scanned(event) {
    const { code, mode, via } = event.detail || {}
    if (mode !== "capture" || !code || !this.scannerTarget.contains(event.target)) return
    event.stopPropagation()
    const field = this.fieldTarget
    field.value = code
    field.focus({ preventScroll: true })
    setTimeout(() => this.refocus())
    field.dispatchEvent(new Event("input", { bubbles: true }))
    field.dispatchEvent(new Event("change", { bubbles: true }))
    if (via === "head") window.dispatchEvent(new CustomEvent("capture:scan-result", { detail: { known: true, code } }))
    else scanFeedback(true, null)
    if (this.hasStatusTarget) this.statusTarget.textContent = ""
    clearTimeout(this.putAwayTimer)
    this.putAwayTimer = setTimeout(() => {
      this.putAway()
      this.refocus()
    }, via === "head" ? PUT_AWAY_MS : 0)
  }

  // The box again, ready for Add, once the press of SCAN that read the code is over: a quick read (ZXing, where there's
  // no built-in detector) lands while SCAN is still down, and the end of the press focuses SCAN. Unless something else
  // has been chosen since.
  refocus() {
    const active = document.activeElement
    if (!active || active === document.body || this.scannerTarget.contains(active)) this.fieldTarget.focus({ preventScroll: true })
  }

  // The head closed itself (×): put it away, unless it couldn't start and is offering a photo instead.
  closed() {
    if (this.scannerTarget.querySelector(".head-photo:not([hidden])")) return
    this.scannerTarget.hidden = true
    this.expanded(false)
  }

  putAway() {
    clearTimeout(this.inViewTimer)
    this.head?.close()
    this.scannerTarget.hidden = true
    this.expanded(false)
  }

  // What the head says: nothing read, the camera blocked (then the head stays out, with Scan from a photo).
  said(event) {
    const { message } = event.detail || {}
    if (this.hasStatusTarget) this.statusTarget.textContent = message || ""
    if (message) this.keepInView()
  }

  expanded(open) {
    if (this.hasButtonTarget) this.buttonTarget.setAttribute("aria-expanded", String(open))
  }
}
