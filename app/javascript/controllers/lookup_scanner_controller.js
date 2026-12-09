import { Controller } from "@hotwired/stimulus"
import { postJSON } from "lib/http"
import { scanFeedback } from "lib/feedback"
import { lookupCandidates } from "lib/barcode_lookup"
import { OfflineStore, onHand } from "lib/offline_store"
import { itemForCode } from "lib/offline_stock"
import { itemPath } from "lib/offline_items"
import { el } from "lib/offline_count"

// The Scan page (ADR-081): what a code is, on the tape under the scanner head's window, with the scanner left ready
// for the next. Codes come from the head's SCAN trigger (scanner:scanned, mode "lookup"), the code box, and a hand
// scanner or an older app's full-screen scanner (scanner_controller hands those on as scanner:lookup). Each is looked
// up on the server (POST /scan, as every scanner does) or, with no connection, on this device's copy of the items and
// places (ADR-048), which knows items by label code, barcode and SKU and places by label code; serial numbers need the
// server. The head's light waits for the answer ("lookup:scan-result"). The last few are kept in the history value,
// so they're still there when you come back to the page.
const KEEP = 4 // the last one on the tape, and three before it under the scanner
const SERVER_WAIT_MS = 5000 // a weak signal: then the device's copy answers

export default class extends Controller {
  static targets = ["tape", "earlier", "earlierList", "status", "announce", "input", "icons"]
  static values = { url: String, itemsUrl: String, user: String, org: String, history: Array }

  connect() {
    this.sequence = 0
    // A lookup cut short by leaving the page doesn't come back as one still going.
    if (this.historyValue.some(entry => entry.state === "looking")) this.historyValue = this.historyValue.filter(entry => entry.state !== "looking")
    // At a desk the box takes typing and a hand scanner's codes, mouse or not (a PC run from a hand scanner has no
    // pointer at all). On a touch screen (and in the apps) the keyboard would cover the scanner, so the cursor waits.
    if (this.hasInputTarget && !matchMedia("(pointer: coarse)").matches && !document.body.classList.contains("native")) {
      this.inputTarget.focus({ preventScroll: true })
    }
  }

  historyValueChanged() { this.draw() }

  // ---- where codes come from -------------------------------------------------------------------------------------

  scanned(event) {
    const { code, symbology, mode, via } = event.detail || {}
    if (mode !== "lookup" || !code) return
    this.lookUp(code, symbology, { fromHead: via === "head" })
  }

  // A hand scanner, or a code from an app's full-screen scanner: shown here instead of going to it.
  handedIn(event) {
    const { code, symbology } = event.detail || {}
    if (!code) return
    event.preventDefault()
    this.lookUp(code, symbology)
  }

  typed(event) {
    event.preventDefault()
    const code = this.inputTarget.value.trim()
    if (!code) return
    this.inputTarget.value = ""
    this.lookUp(code, null)
  }

  // What the scanner head says: nothing read, the camera blocked.
  said(event) {
    const { message, ok } = event.detail || {}
    if (!message) return
    this.statusTarget.textContent = message
    this.statusTarget.classList.toggle("text-muted", !!ok)
    this.statusTarget.classList.toggle("text-warning", !ok)
  }

  // ---- looking up --------------------------------------------------------------------------------------------------

  async lookUp(raw, symbology, { fromHead = false } = {}) {
    const code = String(raw).trim()
    if (!code) return
    const id = `scan-${++this.sequence}-${code}`
    this.statusTarget.textContent = ""
    this.keep({ id, code, state: "looking" })
    const entry = { id, code, ...(await this.answer(code, symbology)) }
    // Pushed off the end by quicker scans while it was looked up: nothing to show it on.
    if (!this.historyValue.some(kept => kept.id === id)) return
    this.keep(entry)
    const known = entry.state === "found"
    if (fromHead) window.dispatchEvent(new CustomEvent("lookup:scan-result", { detail: { known, code } }))
    else scanFeedback(known, this.tapeTarget)
    this.announceTarget.textContent = this.spoken(entry)
  }

  async answer(code, symbology) {
    if (navigator.onLine) {
      const abort = new AbortController()
      const timer = setTimeout(() => abort.abort(), SERVER_WAIT_MS)
      try {
        const { data } = await postJSON(this.urlValue, { code, symbology, mode: "lookup" }, { signal: abort.signal })
        if (data?.status) return this.fromServer(code, data)
        if (data?.error?.message) return { state: "invalid", detail: data.error.message }
      } catch {
        // No answer in time, or no connection after all: the device's copy answers.
      } finally {
        clearTimeout(timer)
      }
    }
    return this.fromDevice(code)
  }

  fromServer(code, data) {
    if (data.status === "unknown") return { state: "unknown", create: data.next_url || null }
    if (data.status !== "found") return { state: "invalid", detail: data.message || "That code couldn't be read. Try again or type it in." }
    if (data.kind === "location") {
      return { state: "found", kind: "location", name: data.location.name, detail: "A place: open it to see what's here", href: data.next_url || data.location.url }
    }
    const item = data.item
    const detail = data.kind === "unit"
      ? [`Serial number ${data.unit.serial_number}`, data.unit.status_label, data.unit.where]
      : [item.sku && `SKU ${item.sku}`, where(item.where, item.places)]
    return { state: "found", kind: data.kind, name: item.name, detail: detail.filter(Boolean).join(" · "), quantity: item.on_hand || null,
             photo: item.photo_url || null, href: data.next_url || item.url }
  }

  // With no connection: the device's copy of the items and places, if it has one.
  async fromDevice(code) {
    const away = navigator.onLine ? "Magpie couldn't be reached" : "You're offline"
    let data = null
    try { data = await new OfflineStore({ user: this.userValue, org: this.orgValue }).all() } catch {}
    if (!data) return { state: "offline", detail: `${away}, and looking up a code needs a connection.` }
    const candidates = new Set(lookupCandidates(code))
    const item = itemForCode(data, code) || data.items.find(i => i.sku && i.sku.toLowerCase() === code.toLowerCase())
    if (item) {
      const levels = (data.levelsByItem.get(item.id) || []).filter(level => Number(level.quantity) > 0)
      const most = new Map()
      for (const level of levels) most.set(level.location_id, (most.get(level.location_id) || 0) + Number(level.quantity))
      const [top] = [...most].sort((a, b) => b[1] - a[1] || a[0] - b[0])
      const detail = [item.sku && `SKU ${item.sku}`, where(top && data.paths.get(top[0]), most.size), "on this device"]
      return { state: "found", kind: "item", name: item.name, detail: detail.filter(Boolean).join(" · "), quantity: amount(onHand(data, item), item),
               href: itemPath(this.itemsUrlValue, item), device: true }
    }
    const place = [...data.locationsById.values()].find(location => location.code && candidates.has(location.code))
    if (place) {
      // A place's own page needs a connection; the items list shows what's there, offline too.
      return { state: "found", kind: "location", name: data.paths.get(place.id) || place.name, detail: "A place, on this device: open it to see what's here",
               href: `${this.itemsUrlValue}?location=${place.id}`, device: true }
    }
    return { state: "offline", detail: `Not on this device. ${away}, so it can't be looked up.` }
  }

  // ---- the tape --------------------------------------------------------------------------------------------------

  keep(entry) {
    const kept = this.historyValue
    this.historyValue = kept.some(old => old.id === entry.id) ? kept.map(old => old.id === entry.id ? entry : old) : [entry, ...kept].slice(0, KEEP)
  }

  draw() {
    if (!this.hasTapeTarget) return
    const [last, ...before] = this.historyValue
    this.tapeTarget.replaceChildren(last ? this.row(last) : el("li", { class: "lookup-idle" }, "What you scan shows here"))
    this.earlierTarget.hidden = before.length === 0
    this.earlierListTarget.replaceChildren(...before.map(entry => this.row(entry)))
  }

  row(entry) {
    const icon = { item: "package", unit: "package", location: "map-pin" }[entry.kind] ||
      { looking: "scan", unknown: "help", offline: "wifi-off", invalid: "alert" }[entry.state] || "package"
    const thumb = entry.photo ? el("img", { class: "lookup-thumb", src: entry.photo, alt: "" }) : el("span", { class: "lookup-thumb", "aria-hidden": "true" }, this.icon(icon))
    let name, detail
    switch (entry.state) {
      case "looking":
        name = el("span", { class: "font-mono" }, entry.code)
        detail = "Looking it up…"
        break
      case "unknown":
        name = ["We don't recognize ", el("span", { class: "font-mono" }, entry.code)]
        detail = entry.create ? el("a", { class: "lookup-create", href: entry.create }, "Create an item with this barcode") : "Nothing was changed."
        break
      case "offline":
      case "invalid":
        name = el("span", { class: "font-mono" }, entry.code)
        detail = entry.detail
        break
      default:
        name = entry.name
        detail = entry.detail
    }
    const text = el("span", { class: "min-w-0" }, el("span", { class: "lookup-name" }, name), detail ? el("span", { class: "lookup-detail" }, detail) : null)
    if (!entry.href) return el("li", { class: "lookup-row", "data-state": entry.state }, el("div", { class: "lookup-main" }, thumb, text, el("span")))
    const [count, ...unit] = String(entry.quantity || "").split(" ")
    const amount = entry.quantity ? el("span", {}, count, unit.length ? [" ", el("small", {}, unit.join(" "))] : null) : null
    const end = el("span", { class: "lookup-qty" }, amount, this.icon("chevron-right"))
    return el("li", { class: "lookup-row", "data-state": entry.state }, el("a", { class: "lookup-main", href: entry.href }, thumb, text, end))
  }

  spoken(entry) {
    switch (entry.state) {
      case "found": return [entry.name, entry.quantity && `${entry.quantity} on hand`, entry.detail].filter(Boolean).join(". ")
      case "unknown": return `We don't recognize ${entry.code}. Nothing was changed.`
      default: return `${entry.code}: ${entry.detail}`
    }
  }

  icon(name) {
    const svg = this.hasIconsTarget && this.iconsTarget.content.querySelector(`[data-icon="${name}"] svg`)?.cloneNode(true)
    return svg || ""
  }
}

// Where it is: the place with the most, and how many others.
function where(top, places) {
  if (!top) return null
  if (places > 2) return `${top} and ${places - 1} other places`
  if (places === 2) return `${top} and 1 other place`
  return top
}

// On hand as the server writes it (Quantity.format): the number, then the unit.
function amount(value, item) {
  const text = Number(value).toLocaleString("en-US", { maximumFractionDigits: item.decimal_places ?? 4 })
  return item.unit ? `${text} ${item.unit}` : text
}
