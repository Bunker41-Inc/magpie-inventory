// One shape for every scan, whatever read it (ADR-091): the camera head, a photo, a hand scanner that types like a
// keyboard, the native apps' scanners, and, later, a manufacturer's scanner reached through a native adapter. Every
// source makes its event here and sends it into the same path (scanner:external, then scanner:scanned or
// scanner:handed), so counting, receiving and looking up never care where a code came from.
//
//   code       the code exactly as read: a string, leading zeros and symbols kept
//   source     "camera", "photo", "hand" (a keyboard-mode scanner), "native" (an app's scanner), "typed", or an
//              adapter's own name ("datawedge", "socket-mobile", …)
//   symbology  the barcode's kind, when the source knows it (normalized by lib/barcode_formats)
//   deviceId   the scanner that read it, when the source can tell (a keyboard-mode scanner can't)
//   mode       what the scan is for on this page (count, receive, lookup, …)
//   at         when it was read (milliseconds since 1970)
//   id         unique to this one scan
//
// Two scans of the same code are two scans: five boxes scanned is five. What's never done twice is one scan: a step
// that changes something (counting, receiving) takes each id once (firstTime).
import { normalizeFormat } from "lib/barcode_formats"
import { uuid } from "lib/http"

export function scanDetail({ code, source, symbology = null, deviceId = null, mode, at, id, ...rest } = {}) {
  return {
    ...rest,
    code: String(code ?? ""),
    source: source || "unknown",
    symbology: normalizeFormat(symbology) || null,
    deviceId: deviceId || null,
    mode,
    at: Number.isFinite(at) ? at : Date.now(),
    id: id ? String(id) : uuid()
  }
}

// Each step keeps the last few hundred ids it has handled; a scan without an id (an older app build) gets one when it
// comes in, so it's always handled.
const seen = new Map()
const KEEP = 300

export function firstTime(id, step) {
  if (!id) return true
  let ids = seen.get(step)
  if (!ids) seen.set(step, ids = new Set())
  if (ids.has(id)) return false
  ids.add(id)
  if (ids.size > KEEP) ids.delete(ids.values().next().value)
  return true
}

// For a native adapter that can run script in the page but has no bridge component (ADR-091):
// window.MagpieScanner.receive({ code, source, symbology, deviceId }). It goes in as a hand scanner's code does.
// Ready once <body data-scanner-ready> is set (scanner_controller); a scan sent before then is lost.
export function handIn(detail) {
  const scan = scanDetail(detail)
  if (!scan.code.trim()) return null
  window.dispatchEvent(new CustomEvent("scanner:external", { detail: scan }))
  return scan.id
}

window.MagpieScanner ||= { receive: handIn }
