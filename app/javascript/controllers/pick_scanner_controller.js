import { Controller } from "@hotwired/stimulus"
import { postJSON } from "lib/http"
import { visitFromScript } from "lib/native_in_place"
import { scanRow, tapeIcons } from "lib/scan_tape"
import { scanFeedback } from "lib/feedback"

// Choosing the item with the scanner head built into a stock screen (ADR-082): the "which item?" step of Update stock,
// Move stock, Check out and Add what came in, and Use stock and Log waste. One pull of SCAN reads one code
// (scanner:scanned from the head, in the screen's mode), looked up as every scan is (POST /scan with
// the mode). The tape says what it is and the head's light waits for the answer ("<mode>:scan-result"): an item goes
// green with its name and the screen carries on to it (next_url), as a place's label does on Update stock and Move
// stock; a code that's nothing goes amber, offering to create an item to people who can, and the scanner stays ready.
// On a screen drawn offline (mode "choose", ADR-049) the screen finds the item on the device (StockScreen#scanned) and
// answers itself; this writes the tape. A hand scanner's codes, an older app's full-screen scanner's and a photo's come
// out of the head too (ADR-083), so they show on the tape the same way.
const CARRY_ON_MS = 350 // green, with the item's name, for a moment before the screen moves on
const PLACES = ["adjust", "deliver", "move"] // the screens a place's label starts at that place

export default class extends Controller {
  static targets = ["tape", "status", "icons"]
  static values = { mode: String, url: String }

  connect() {
    this.icon = tapeIcons(this.hasIconsTarget ? this.iconsTarget : null)
    this.sequence = 0
    this.resultEvent = `${this.modeValue}:scan-result`
    this.resultBound = (event) => this.show(event.detail || {})
    window.addEventListener(this.resultEvent, this.resultBound)
  }

  disconnect() {
    clearTimeout(this.carryOnTimer)
    window.removeEventListener(this.resultEvent, this.resultBound)
  }

  scanned(event) {
    const { code, symbology, mode, via } = event.detail || {}
    if (mode !== this.modeValue || !code || !this.element.contains(event.target)) return
    this.said({ detail: {} })
    // Drawn offline, the screen has answered already (it's on the device).
    if (mode !== "choose") this.lookUp(code, symbology, { light: via === "head" })
  }

  // What the scanner head says: nothing read, the camera blocked.
  said(event) {
    const { message } = event.detail || {}
    this.statusTarget.textContent = message || ""
  }

  async lookUp(code, symbology, { light }) {
    const sequence = ++this.sequence
    clearTimeout(this.carryOnTimer)
    this.show({ state: "looking", code })
    const answer = { code, ...(await this.answer(code, symbology)) }
    if (sequence !== this.sequence) return // another code was read meanwhile
    window.dispatchEvent(new CustomEvent(this.resultEvent, { detail: answer }))
    if (!light) scanFeedback(answer.known, null) // the head's light beeps for its own reads
    if (answer.next) this.carryOnTimer = setTimeout(() => visitFromScript(answer.next), CARRY_ON_MS)
  }

  async answer(code, symbology) {
    let data
    try {
      ({ data } = await postJSON(this.urlValue, { code, symbology, mode: this.modeValue }))
    } catch {
      return { known: false, state: "offline", detail: navigator.onLine ? "Magpie couldn't be reached. Try again, or search below." : "You're offline. Search below instead." }
    }
    if (!data?.status) return { known: false, state: "invalid", detail: data?.error?.message || "Something went wrong looking that up. Try again." }
    if (data.status === "unknown") return { known: false, state: "unknown", create: data.next_url || null }
    if (data.status !== "found") return { known: false, state: "invalid", detail: data.message || "That code couldn't be read. Try again or search below." }
    if (data.kind === "location") {
      if (!PLACES.includes(this.modeValue)) return { known: false, state: "invalid", name: data.location.name, detail: "That's a place. Scan the item's barcode." }
      return { known: true, state: "found", kind: "location", name: data.location.name, detail: "A place: now the item", next: data.next_url }
    }
    const detail = data.kind === "unit" ? `Serial number ${data.unit.serial_number}` : code
    return { known: true, state: "found", kind: data.kind, name: data.item.name, detail, next: data.next_url }
  }

  show(entry) {
    if (!entry.state) return
    this.tapeTarget.replaceChildren(scanRow(entry, this.icon))
    this.tapeTarget.setAttribute("data-filled", "")
  }
}
