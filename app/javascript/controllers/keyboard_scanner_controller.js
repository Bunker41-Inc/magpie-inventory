import { Controller } from "@hotwired/stimulus"
import { HandScanReader, loadSettings, endKeys, markUsed, wasUsed } from "lib/hand_scanner"
import { scanDetail } from "lib/scan_events"
import { scanFeedback } from "lib/feedback"
import { toast } from "lib/toast"

// Hand scanners that type like a keyboard (USB, Bluetooth, a rugged phone's built-in scanner in keyboard mode), on
// <body> (ADR-091). It listens as each key goes down, before the field or button it goes to acts on it, and tells a
// scanner's burst (lib/hand_scanner: fast, long enough, ending in Enter or Tab, or a pause) from a person typing.
// A burst that is a scan goes out as every scan does (scanner:external, lib/scan_events) for the page's mode.
//
// Where the cursor is decides what a scan does:
//   page    nothing that takes typing has focus, or a button or checkbox does: it's the page's scan
//   number  a number box (inputmode decimal, type number, data-hand-scan="capture"): a barcode is never a quantity,
//           so the box is put back as it was and the scan is the page's; on a page that takes no scans, it says so
//   text    any other box (search, a barcode box, notes): the scanner types into it, as a keyboard does
//   test    the scanner test on Your account (data-hand-scan="test"): typed in, and measured
const NOT_TYPED = ["checkbox", "radio", "button", "submit", "reset", "file", "range", "color", "image"]
const ENDS = ["Enter", "Tab"]

export function placeOf(element) {
  const mark = element?.closest?.("[data-hand-scan]")?.dataset.handScan
  const editable = element?.isContentEditable || element?.tagName === "TEXTAREA" || element?.tagName === "SELECT" ||
    (element?.tagName === "INPUT" && !NOT_TYPED.includes(element.type))
  if (!editable) return "page"
  if (mark === "test") return "test"
  if (mark === "type") return "text"
  if (mark === "capture") return "number"
  if (element.tagName === "INPUT" && (element.type === "number" || element.inputMode === "decimal")) return "number"
  return "text"
}

const snapshot = (field) => {
  let start = null
  let end = null
  try { start = field.selectionStart; end = field.selectionEnd } catch {}
  return { value: field.value, start, end }
}

// The scanner's characters went into the box before they could be told from typing: take them out again. The input
// event lets the box's own controller see its value is what it was (a count line's save then has nothing new to send).
const restore = (field, before) => {
  if (!field || !before || field.value === before.value) return
  field.value = before.value
  try { if (before.start !== null) field.setSelectionRange(before.start, before.end) } catch {}
  field.dispatchEvent(new Event("input", { bubbles: true }))
}

export default class extends Controller {
  connect() {
    this.reload()
    if (wasUsed()) document.documentElement.dataset.handScanner = "used"
    this.focused()
  }

  disconnect() {
    this.reset()
    clearTimeout(this.focusTimer)
  }

  // data-action="hand-scanner:settings@window->keyboard-scanner#reload": saved on Your account.
  reload() {
    this.settings = loadSettings()
    this.reader = new HandScanReader(this.settings)
    this.reset()
  }

  // Also on visibilitychange: a burst cut off by the app going to the background isn't finished by the next key.
  reset() {
    this.reader?.reset()
    clearTimeout(this.pauseTimer)
    this.place = null
    this.target = null
    this.before = null
    this.unidentifiedAt = 0
  }

  // data-action="keydown->keyboard-scanner#key:capture"
  key(event) {
    if (event.metaKey || event.ctrlKey || event.altKey || event.repeat) { this.reset(); return }
    const now = event.timeStamp || performance.now()
    const place = placeOf(event.target)
    if ((place !== "test" && this.reader.stale(now)) || (this.reader.started && event.target !== this.target)) this.reset()
    if (place === "text") { this.reset(); return }

    if (endKeys(this.settings).includes(event.key) || (place === "test" && ENDS.includes(event.key))) {
      this.end(event, place)
      return
    }
    if (event.key === "Unidentified" || event.key === "Process") { this.unidentifiedAt = now; return }
    if (event.key.length !== 1) return // Shift, Caps Lock: scanners press Shift for capitals

    this.typed(event.key, now, event.target, place)
    // Mid-scan, the page's own keys (/ for Search) and a focused button's (space presses it) stay still.
    if (place === "page" && this.reader.fast()) { event.preventDefault(); event.stopPropagation() }
  }

  // Some Android keyboards send "Unidentified" as the key and the character as the text about to go in (the input
  // method's way). data-action="beforeinput->keyboard-scanner#input:capture"
  input(event) {
    const at = this.unidentifiedAt
    this.unidentifiedAt = 0
    const now = event.timeStamp || performance.now()
    if (!at || now - at > 100 || event.inputType !== "insertText" || !event.data) return
    const place = placeOf(event.target)
    if (place === "text") return
    if (this.reader.started && event.target !== this.target) this.reset()
    this.typed(event.data, now, event.target, place)
  }

  typed(text, at, target, place) {
    if (place !== "test" && this.reader.stale(at)) this.reset()
    if (!this.reader.started) {
      this.place = place
      this.target = target
      this.before = place === "number" ? snapshot(target) : null
    }
    this.reader.add(text, at)
    if (this.settings.ending === "pause") {
      clearTimeout(this.pauseTimer)
      this.pauseTimer = setTimeout(() => this.paused(), this.settings.gap * 3 + 20)
    }
  }

  end(event, place) {
    if (!this.reader.started) return // Enter or Tab on its own
    if (place === "test") { event.preventDefault(); this.report(event.key); return }
    const code = this.reader.finish()
    const { place: where, target, before } = this
    this.reset()
    if (code === null) return // a person typing, then Enter or Tab: it does what it always does
    event.preventDefault()
    event.stopImmediatePropagation()
    this.take(code, where, target, before)
  }

  // A scanner set to send nothing after a code: the burst ends when the characters stop.
  paused() {
    if (!this.reader.started) return
    if (this.place === "test") { this.report(null); return }
    const code = this.reader.finish()
    const { place, target, before } = this
    this.reset()
    if (code !== null) this.take(code, place, target, before)
  }

  take(code, place, target, before) {
    if (place === "number") restore(target, before)
    const mode = document.querySelector("[data-scan-mode]")?.dataset.scanMode
    if (place === "number" && !mode) {
      // Nothing on this page takes a scan from a number box: say so, rather than leave the form.
      scanFeedback(false, target)
      toast(`Scanned ${code}. That box takes a number, so the code wasn't put in it.`)
      return
    }
    markUsed()
    window.dispatchEvent(new CustomEvent("scanner:external", { detail: scanDetail({ code, source: "hand", mode: mode || "lookup" }) }))
  }

  // The scanner test (hand_scanner_setup_controller) hears what was read and how.
  report(ended) {
    const { target } = this
    const report = this.reader.report()
    const endingMatches = ended ? endKeys(this.settings).includes(ended) : this.settings.ending === "pause"
    this.reset()
    if (report.scan && endingMatches) markUsed()
    target?.dispatchEvent(new CustomEvent("hand-scanner:tested", { bubbles: true,
      detail: { ...report, ended, endingMatches, scan: report.scan && endingMatches } }))
  }

  // What the scanners on screen say about a hand scanner: ready, or typing into the box the cursor is in.
  // data-action="focusin->keyboard-scanner#focused focusout->keyboard-scanner#focused"
  focused() {
    clearTimeout(this.focusTimer)
    this.focusTimer = setTimeout(() => {
      const root = document.documentElement
      if (placeOf(document.activeElement) === "text") root.dataset.handScannerTyping = ""
      else delete root.dataset.handScannerTyping
    }, 0)
  }
}
