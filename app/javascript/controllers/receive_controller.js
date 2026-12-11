import { Controller } from "@hotwired/stimulus"
import { scanFeedback } from "lib/feedback"
import { firstTime } from "lib/scan_events"
import { el } from "lib/offline_count"
import { tapeRow, tapeIdle, tapeIcons } from "lib/scan_tape"

// Receiving a purchase order. Serial numbers are typed (a keyboard scanner
// types into the box too) or scanned. An order with serial-numbered lines has
// one scanner head (ADR-082): each press of SCAN adds one serial number to the
// box whose Scan button was pressed or that was last clicked in, or the only
// one, and its tape says which item it went to, or why it didn't. A hand
// scanner used with the cursor outside a box lands there too
// (data-scan-mode="receive"), as does an older app's full-screen scanner, so a
// scan never leaves the form.
export default class extends Controller {
  static targets = ["quantity", "serials", "message", "tape", "status", "icons"]
  static outlets = ["scan-head"]

  connect() {
    this.icon = tapeIcons(this.hasIconsTarget ? this.iconsTarget : null)
    this.serialsTargets.forEach(field => this.describe(field))
    this.drawTarget()
  }

  // The serial number box a scan without a line goes to.
  choose(event) {
    this.lineId = String(event.params?.line ?? event.target.dataset.lineId)
    this.say(null)
    this.drawTarget()
  }

  // A line's Scan button: the scanner head's scans go to its box, and its camera opens, brought into view if it's
  // scrolled away. An older app opens its full-screen scanner instead (scan_head_controller#open).
  scanHere(event) {
    this.choose(event)
    if (!this.hasScanHeadOutlet) return
    this.scanHeadOutletElement.scrollIntoView({ block: "nearest" })
    this.scanHeadOutlet.open()
  }

  // One line at a time (walk_controller): a scan with no line goes to the line on screen.
  walkedTo(event) {
    this.lineId = String(event.detail.id)
    this.drawTarget()
  }

  // Serial-numbered lines fill in from the serial numbers instead.
  fillAll() {
    this.quantityTargets.filter(i => i.dataset.serialized !== "true").forEach(input => { input.value = input.dataset.outstanding })
    this.dispatch("refresh", { prefix: "walk" })
  }

  scanned(event) {
    const { code, mode, context, via, id } = event.detail || {}
    if (mode !== "receive" || !code) return
    if (!firstTime(id, "receive")) return // the same scan twice (lib/scan_events); the same code twice is two
    const field = this.fieldFor(context)
    if (!field) {
      const none = this.serialsTargets.length === 0
      const message = none
        ? `${code} wasn't added: nothing on this order takes serial numbers. Enter how many arrived instead.`
        : `${code} wasn't added. Choose Scan beside the item it belongs to, or click in its Serial numbers box, then scan again.`
      return this.answer({ code, via, message, row: { state: "invalid", iconName: "help", name: [this.mono(code), " wasn't added"],
                                                     detail: "Choose Scan beside the item it belongs to, then scan again." } })
    }
    this.say(null)
    // A serial number is one unit of its item: already in its box, or another line's for the same item, it's the same
    // unit scanned again.
    const twin = this.serialsTargets.find(box => box.dataset.itemId === field.dataset.itemId &&
                                                 this.serialsIn(box).some(serial => serial.toLowerCase() === code.toLowerCase()))
    if (twin) {
      const message = `${code} is already in the list`
      this.describe(twin, message)
      return this.answer({ code, via, message, field: twin, row: { state: "invalid", iconName: "alert", name: [this.mono(code), " is already in the list"],
                                                                   detail: `${twin.dataset.itemName} · ${this.progress(twin)}` } })
    }
    field.value = [...this.serialsIn(field), code].join("\n")
    this.serialsChanged({ target: field })
    this.answer({ code, via, field, ok: true, message: `${code} added · ${this.progress(field)}`,
                  row: { state: "found", iconName: "check", name: this.mono(code), detail: `Added to ${field.dataset.itemName} · ${this.progress(field)}` } })
  }

  // What a scan came to: on the tape (the scanner head's light waits for it when it read the code, else the beep or
  // buzz). Without a scanner head (nothing on the order takes serial numbers), the message at the top says why it
  // wasn't added.
  answer({ code, via, message, row, field = null, ok = false }) {
    if (!this.hasTapeTarget) this.say(ok ? null : message)
    this.drawTape(tapeRow(row, this.icon))
    if (via === "head") window.dispatchEvent(new CustomEvent("receive:scan-result", { detail: { known: ok, code } }))
    else scanFeedback(ok, field || (this.hasTapeTarget ? this.tapeTarget : this.messageTarget))
  }

  // What the scanner head says: nothing read, the camera blocked.
  said(event) {
    if (this.hasStatusTarget) this.statusTarget.textContent = event.detail?.message || ""
  }

  // Before a scan: which item scans go to, or how to choose one.
  drawTarget() {
    if (!this.hasTapeTarget) return
    if (this.hasStatusTarget) this.statusTarget.textContent = ""
    const field = this.fieldFor(null)
    if (!field) return this.drawTape(tapeIdle("Choose Scan beside an item to scan its serial numbers"))
    this.drawTape(tapeRow({ state: "target", iconName: "scan", name: field.dataset.itemName, detail: `Scans go here · ${this.progress(field)}` }, this.icon))
  }

  drawTape(row) {
    if (this.hasTapeTarget) this.tapeTarget.replaceChildren(row)
  }

  mono(code) { return el("span", { class: "font-mono" }, code) }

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

  // The box for this scan: the line it came with, else the box chosen last
  // (its Scan button, a click in it, the line on screen one at a time), else
  // the only one.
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
