import { Controller } from "@hotwired/stimulus"
import { scanFeedback, scanStatus } from "lib/feedback"

// Receiving a purchase order. Serial numbers are typed (a keyboard scanner
// types into the box too) or scanned with the camera or the native apps: a
// "receive" scan adds to the box whose Scan button was pressed or that was
// last clicked in. A hand scanner used with the cursor outside a box lands
// there too (data-scan-mode="receive"), so a scan never leaves the form.
export default class extends Controller {
  static targets = ["quantity", "serials", "message"]

  connect() { this.serialsTargets.forEach(field => this.describe(field)) }

  // The serial number box a scan without a line goes to.
  choose(event) {
    this.lineId = String(event.params?.line ?? event.target.dataset.lineId)
    this.say(null)
  }

  // One line at a time (walk_controller): a scan with no line goes to the line on screen.
  walkedTo(event) { this.lineId = String(event.detail.id) }

  // Serial-numbered lines fill in from the serial numbers instead.
  fillAll() {
    this.quantityTargets.filter(i => i.dataset.serialized !== "true").forEach(input => { input.value = input.dataset.outstanding })
    this.dispatch("refresh", { prefix: "walk" })
  }

  scanned(event) {
    const { code, mode, context } = event.detail || {}
    if (mode !== "receive" || !code) return
    const field = this.fieldFor(context)
    if (!field) {
      const message = this.serialsTargets.length === 0
        ? `${code} wasn't added: nothing on this order takes serial numbers. Enter how many arrived instead.`
        : `${code} wasn't added. Click in the Serial numbers box it belongs to, then scan again.`
      this.say(message)
      scanStatus(message, false)
      scanFeedback(false, this.messageTarget)
      return
    }
    this.say(null)
    const serials = this.serialsIn(field)
    if (serials.some(s => s.toLowerCase() === code.toLowerCase())) {
      this.describe(field, `${code} is already in the list`)
      scanStatus(`${code} is already in the list`, false)
      scanFeedback(false, field)
      return
    }
    field.value = [...serials, code].join("\n")
    this.serialsChanged({ target: field })
    scanStatus(`${code} added · ${this.progress(field)}`)
    scanFeedback(true, field)
  }

  // One unit per serial number: with single units, the count fills in how many arrived.
  serialsChanged({ target: field }) {
    const count = this.serialsIn(field).length
    const quantity = this.quantityTargets.find(i => i.dataset.lineId === field.dataset.lineId)
    if (quantity && count > 0 && Number(field.dataset.perPackage) === 1) quantity.value = count
    this.describe(field)
  }

  describe(field, message = null) {
    const hint = document.getElementById(`${field.id}_count`)
    if (hint) hint.textContent = message || this.progress(field)
  }

  // "2 of 3 entered": against how many are still expected, or, for packs,
  // how many units the packages that arrived hold.
  progress(field) {
    const count = this.serialsIn(field).length
    const quantity = this.quantityTargets.find(i => i.dataset.lineId === field.dataset.lineId)
    const perPackage = Number(field.dataset.perPackage) || 1
    const expected = perPackage !== 1 && quantity?.value ? Number(quantity.value) * perPackage : Number(field.dataset.outstanding)
    return expected ? `${count} of ${expected} entered` : `${count} entered`
  }

  serialsIn(field) { return field.value.split(/[\n,]/).map(s => s.trim()).filter(Boolean) }

  // The box for this scan: the line it came with (the camera's Scan button),
  // else the box chosen last, else the only one.
  fieldFor(context) {
    const byLine = (id) => id != null && this.serialsTargets.find(f => f.dataset.lineId === String(id))
    return byLine(context) || byLine(this.lineId) || (this.serialsTargets.length === 1 ? this.serialsTargets[0] : null)
  }

  say(message) {
    if (!this.hasMessageTarget) return
    this.messageTarget.textContent = message || ""
    this.messageTarget.hidden = !message
  }
}
