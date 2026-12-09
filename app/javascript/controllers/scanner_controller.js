import { Controller } from "@hotwired/stimulus"
import { postJSON } from "lib/http"
import { scanFeedback } from "lib/feedback"
import { normalizeFormat } from "lib/barcode_formats"
import { visitFromScript } from "lib/native_in_place"
import { webCameraInApp } from "lib/camera_choice"

// Scanning that isn't a scanner head's own (the heads read the camera, ADR-083), on <body>:
//   - the Scan buttons that aren't part of a head (the tab bar's, Home's, Search's, the item list's): they press SCAN on
//     the head in view, or open the Scan page with its camera on (ADR-081). An older app build (no scan-head component,
//     and not the Android app, whose web view plays the page's camera) opens its full-screen scanner instead.
//   - codes from a hand scanner (keyboard_scanner_controller) and from an older app's full-screen scanner
//     (scanner:external). Counting and receiving take them as they come (scanner:scanned); in any other mode the head
//     on screen for it shows them on its tape (scanner:handed). With no head for them, what the code is opens, as a
//     lookup does (POST /scan, the endpoint every scanner uses), and anything else goes to the Scan page, which says
//     what it is (and, offline, what it is on this device).
const CONTINUOUS_MODES = ["count", "receive"]

// The page's scan mode: scans count on a count, receive on a delivery, choose the item on a stock screen.
const pageMode = () => document.querySelector("[data-scan-mode]")?.dataset.scanMode || "lookup"

export default class extends Controller {
  static values = { scanUrl: String, pageUrl: String }

  connect() {
    // The native apps hand codes in only once this is set: a `scanner:external` sent before connect() would be lost.
    this.element.dataset.scannerReady = "true"
    this.externalScanBound = (event) => this.externalScan(event)
    window.addEventListener("scanner:external", this.externalScanBound)
  }

  disconnect() {
    delete this.element.dataset.scannerReady
    window.removeEventListener("scanner:external", this.externalScanBound)
  }

  // data-action="scanner#open"
  open(event) {
    event?.preventDefault?.()
    if (window.MagpieScanHeadPull?.()) return
    if (window.MagpieNative?.scan && !window.MagpieNative.scanHead && !webCameraInApp()) {
      const mode = pageMode()
      window.MagpieNative.scan({ mode, continuous: CONTINUOUS_MODES.includes(mode) })
      return
    }
    window.Turbo.visit(`${this.pageUrlValue}?open=1`)
  }

  // Codes from hardware (keyboard wedge) scanners or an older app's full-screen scanner.
  externalScan(event) {
    const { code: raw, format, symbology, mode: asked } = event.detail || {}
    const code = String(raw || "").trim()
    if (!code) return
    const detail = { code, symbology: normalizeFormat(symbology || format), mode: asked || pageMode() }
    if (CONTINUOUS_MODES.includes(detail.mode)) {
      window.dispatchEvent(new CustomEvent("scanner:scanned", { detail }))
      return
    }
    // A scanner head on screen for this mode shows it (scan_head_controller#handed).
    if (!window.dispatchEvent(new CustomEvent("scanner:handed", { cancelable: true, detail }))) return
    this.goTo(detail)
  }

  async goTo({ code, symbology, mode }) {
    if (this.busy) return
    this.busy = true
    try {
      if (navigator.onLine) {
        const { data } = await postJSON(this.scanUrlValue, { code, symbology, mode })
        if (data?.status === "found" && data.next_url) {
          scanFeedback(true, null)
          visitFromScript(data.next_url)
          return
        }
      }
    } catch {
      // No connection after all: the Scan page looks it up on the device.
    } finally {
      this.busy = false
    }
    scanFeedback(false, null)
    window.Turbo.visit(`${this.pageUrlValue}#code=${encodeURIComponent(code)}`)
  }
}
