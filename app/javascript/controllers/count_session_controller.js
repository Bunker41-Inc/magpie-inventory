import { Controller } from "@hotwired/stimulus"
import { postJSON, uuid } from "lib/http"
import { scanFeedback } from "lib/feedback"
import { firstTime, handIn } from "lib/scan_events"
import { Outbox } from "lib/outbox"
import { KV } from "lib/kv"
import { lookupCandidates, indexLines } from "lib/barcode_lookup"
import { visitFromScript } from "lib/native_in_place"
import { PER_PAGE, currentLines, linesFor, lineRow, emptyState, el, packMultiplier, walkOrder, quantityText } from "lib/offline_count"
import { warmScanner, serverReached } from "lib/pwa"
import { SOUND_KEY, buzz, click, soundOn, takeOffAt } from "lib/tactile"
import { drawWheels } from "lib/wheels"
import { shortTime } from "lib/time_zone"
import { announce } from "lib/accessibility"

// The counting screen. Every action (scan, typed quantity, +/-) becomes an
// entry with a client UUID, is written to the device outbox first, then sent.
// If the network drops, entries wait on the device and sync automatically;
// the server applies each UUID once, so retries never double count.
//
// Offline, the list is drawn on the device instead (renderOffline): any tab,
// place, search or page of the count, from its lines kept here (the snapshot)
// with what's still waiting to be sent on top. The snapshot follows what's
// counted, here and by others, so it's up to date when the connection goes.
//
// Counting one item at a time (the tally, design direction D) is drawn here too, from the same lines, online and
// offline alike. Each tap is an entry like the list's − and +. Finishing works offline: "count.submit" goes into the
// outbox after the count's entries (ADR-057).
const MODE_KEY = "magpie:count-mode"
// A typed number this far from what was expected is asked about (never refused): at least FAR_GAP off, and three
// times as many or a third as many. The same rule flags a line for whoever reviews the count (Counts::FarOff).
const FAR_GAP = 5
const FAR_RATIO = 3
// The most one count can be (Counts::RecordEntry::MAX_QUANTITY): the server refuses anything bigger.
const MAX_COUNT = 1000000
// How far the thumbwheel turns for each step: dragging it past one more of these counts one more.
const RIB = 16

// How much of the bottom of the screen the tab bar and its raised Scan button cover (none from lg up, where it's hidden).
function tabBarCover() {
  const bar = [...document.querySelectorAll("nav[aria-label='Primary']")]
    .find(nav => nav.getClientRects().length && getComputedStyle(nav).position === "fixed")
  return bar ? Math.max(0, window.innerHeight - bar.getBoundingClientRect().top) + 24 : 0
}

const scrolling = () => matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"

// Shortens a long item name from the middle, keeping its end, where the part number usually is: a part number in
// brackets stays whole ("Transmission friction disc (TR-23661)" → "Transmissi… (TR-23661)").
function middleTrim(text, max) {
  const value = String(text || "")
  if (value.length <= max) return value
  const code = value.match(/\s(\([^()]{1,14}\))$/)?.[1]
  if (code && code.length < max - 4) return `${value.slice(0, max - code.length - 2).trimEnd()}… ${code}`
  const tail = Math.floor((max - 1) / 2)
  return `${value.slice(0, max - 1 - tail).trimEnd()}…${value.slice(-tail).trimStart()}`
}

export default class extends Controller {
  static targets = ["row", "input", "location", "scanQuantity", "last", "sync", "list", "progress", "refused", "lotDialog", "lines", "icons",
                    "modeBar", "modeButton", "soundButton", "tally", "tallyTemplate", "listView", "workspace", "finishedOffline", "finishedTemplate"]
  static values = { entriesUrl: String, snapshotUrl: String, countId: Number, countName: String, locationId: Number, org: String, user: Number,
                    mutationsUrl: String, finishedUrl: String }

  connect() {
    this.outbox = new Outbox(`${this.userValue}:${this.orgValue}`)
    this.kv = new KV(`${this.userValue}:${this.orgValue}`)
    this.setupMode()
    this.keepCounter = event => this.keepCounterThroughMorph(event)
    this.afterMorph = () => this.morphed()
    this.element.addEventListener("turbo:before-morph-element", this.keepCounter)
    document.addEventListener("turbo:morph", this.afterMorph)
    this.loadSnapshot()
    this.checkFinishedOffline()
    this.flush()
    this.timer = setInterval(() => this.flush(), 15000)
    // The camera's barcode reader, kept on the device in case it's needed offline (the native apps scan natively).
    if (this.hasIconsTarget && !document.body.classList.contains("native")) warmScanner()
  }

  disconnect() {
    this.element.removeEventListener("turbo:before-morph-element", this.keepCounter)
    document.removeEventListener("turbo:morph", this.afterMorph)
    this.audio?.close?.()
    clearInterval(this.timer); clearTimeout(this.retryTimer); clearTimeout(this.foundCodesTimer); clearTimeout(this.commitTimer); clearTimeout(this.announceTimer)
    if (this.saveTimer) { clearTimeout(this.saveTimer); this.saveSnapshot() }
  }

  // The progress card is replaced by live updates from other counters too: keep the rest in step with it.
  progressTargetConnected(card) { this.syncCounts(Number(card.dataset.counted), Number(card.dataset.total)) }

  // ---- offline snapshot (resolve scans on the device) -------------------------

  get snapshotKey() { return `count:${this.countIdValue}` }

  async loadSnapshot() {
    const cached = await this.kv.get(this.snapshotKey)
    if (cached) this.useSnapshot(cached)
    if (cached && this.offlineView()) this.renderOffline()
    else if (cached) this.renderTally()
    if (!navigator.onLine || !this.snapshotUrlValue) return
    try {
      const response = await fetch(this.snapshotUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return this.noTally()
      const snapshot = await response.json()
      await this.kv.set(this.snapshotKey, snapshot)
      this.useSnapshot(snapshot)
      this.reached()
      if (!cached && this.offlineView()) this.renderOffline()
      else this.renderTally()
    } catch {
      // The device is online but the server can't be reached: carry on from the device.
      this.networkFailed = true
      this.renderOffline()
      this.noTally()
    }
  }

  useSnapshot(snapshot) {
    this.snapshot = snapshot
    this.lines = snapshot.lines || []
    this.index = indexLines(this.lines)
    const farOff = this.farOffLater
    this.farOffLater = null
    farOff?.()
  }

  // A line counted here (from the server's answer: kept at once, as the page may be closed or reloaded any moment) or
  // by someone else (a row replaced by a live update: kept shortly, once a burst of them is over).
  rememberLine({ id, counted_quantity, status, ...rest }, { now = true } = {}) {
    if (!this.lines) return
    const line = this.lines.find(l => String(l.id) === String(id))
    if (line) Object.assign(line, { counted_quantity, status })
    else if (rest.item_name) {
      // New to the count (found while counting): enough of it to list it offline.
      this.lines.push({ id, counted_quantity, status, item_id: rest.item_id, item_name: rest.item_name, location_id: rest.location_id,
                        location_path: rest.location_name, unit: rest.unit, added: true, barcodes: [], packs: [] })
    }
    clearTimeout(this.saveTimer)
    if (now) this.saveSnapshot()
    else this.saveTimer = setTimeout(() => this.saveSnapshot(), 500)
  }

  saveSnapshot() {
    this.saveTimer = null
    if (this.snapshot) this.kv.set(this.snapshotKey, { ...this.snapshot, lines: this.lines })
  }

  rowTargetConnected(row) {
    if (!this.lines || row.hasAttribute("data-offline-row") || this.offlineView()) return
    const value = row.querySelector("[data-count-session-target='input']")?.value.trim().replace(/,/g, "")
    this.rememberLine({ id: row.dataset.lineId, status: row.dataset.status, counted_quantity: value ? value : null }, { now: false })
  }

  // A code's line anywhere in the count: the only one, or the one at the place of the item the counter is on.
  lineAnywhere(code) {
    const matches = this.linesForCode(code)
    if (matches.length === 1) return matches[0]
    const here = this.tallyLine && matches.filter(l => String(l.location_id) === String(this.tallyLine.location_id))
    return here?.length === 1 ? here[0] : null
  }

  inSeveralPlaces(code) { return new Set(this.linesForCode(code).map(l => String(l.location_id))).size > 1 }

  linesForCode(code) {
    if (!this.index) return []
    for (const candidate of lookupCandidates(code)) {
      const matches = this.index.get(candidate)
      if (matches?.length) return matches
    }
    return []
  }

  localLine(code, locationId) {
    if (!this.index) return null
    for (const candidate of lookupCandidates(code)) {
      const matches = this.index.get(candidate)
      if (!matches) continue
      const here = matches.filter(l => String(l.location_id) === String(locationId))
      // Several lots of it here: the server asks which one (Counts::LotNeeded).
      return here.length === 1 ? here[0] : null
    }
    return null
  }

  // ---- inputs --------------------------------------------------------------

  scanned(event) {
    const { code, symbology, mode, id } = event.detail || {}
    if (mode !== "count" || !code) return
    if (!firstTime(id, "count")) return // the same scan twice (lib/scan_events); the same code twice is two
    if (this.finishedShown) { this.say("Counting is finished on this device.", false); return }
    const quantity = this.hasScanQuantityTarget ? (this.scanQuantityTarget.value || "1") : "1"
    if (event.detail?.via === "head") this.headScanAt = Date.now()
    // No place chosen (a count of several): the item wherever it is in the count, or, if it's in more than one, at the
    // place of the item the counter is on. A code that isn't in the count is kept there too, or, with nowhere to go,
    // kept without a place: naming it asks where it was (Counts::FoundCodes). A location label switches places.
    let locationId = this.currentLocationId()
    let line = locationId ? this.localLine(code, locationId) : this.lineAnywhere(code)
    if (!locationId) locationId = line?.location_id || this.tallyLine?.location_id || null
    if (!locationId && this.inSeveralPlaces(code)) {
      this.scanResult(false)
      scanFeedback(false)
      this.say("That item is in more than one place in this count. Choose where you're counting (Counting at…), then scan it again.", false)
      return
    }
    if (line) {
      // Known on this device: count it immediately and send the exact line.
      // A pack's barcode counts the whole pack; the server works it out the same way.
      const row = this.findRow(line.id)
      if (row) {
        const input = row.querySelector("[data-count-session-target='input']")
        input.value = this.format((parseFloat(input.value) || 0) + (parseFloat(quantity) || 1) * packMultiplier(code, line))
      }
      if (!navigator.onLine || this.networkFailed) { scanFeedback(true, row); this.say(`${line.item_name}: counted on this device`, true) }
      this.showLine(row)
      const from = this.mode === "tally" ? this.tallyId : null
      this.scanResult(true)
      this.enqueue({ line_id: line.id, code, symbology, quantity, mode: "add", source: "scan" }, { row, label: line.item_name })
        .then(async (op) => {
          await this.tallyJump(line.id)
          this.rememberScan({ lineId: line.id, quantity: (parseFloat(quantity) || 1) * packMultiplier(code, line), from, label: line.item_name })
          const here = String(this.tallyLine?.id) === String(line.id) ? this.tallyShown : null
          this.tapeAdd({ opId: op.id, lineId: line.id, name: line.item_name, quantity: here, state: this.online() ? "saving" : "device" })
        })
    } else {
      this.forgetScan()
      if (!navigator.onLine || this.networkFailed) {
        this.scanResult(false)
        this.say(`${code} saved — it will be matched when you're back online`, true)
      }
      this.enqueue({ code, symbology, quantity, mode: "add", location_id: locationId, source: "scan" }, { label: code })
        .then(op => this.tapeAdd({ opId: op.id, lineId: null, name: code, quantity: null, state: this.online() ? "saving" : "device" }))
    }
  }

  increment(event) { this.step(event, 1) }
  decrement(event) { this.step(event, -1) }

  step(event, delta) {
    const row = event.target.closest("[data-line-id]")
    const input = row.querySelector("[data-count-session-target='input']")
    const current = parseFloat(input.value) || 0
    if (delta < 0 && current <= 0) return
    input.value = this.format(current + delta)
    this.enqueue({ line_id: row.dataset.lineId, quantity: String(delta), mode: "add", source: "manual" }, { row })
  }

  commit(event) {
    const input = event.target
    const row = input.closest("[data-line-id]")
    const value = input.value.trim().replace(/,/g, "")
    if (value === "" || value === input.dataset.committed) return
    if (!/^\d+(\.\d+)?$/.test(value)) { this.say("Enter a number like 12 or 2.5", false); scanFeedback(false, row); return }
    if (this.barcodeAsked(input.value.trim(), input, row)) return
    input.dataset.committed = value
    this.enqueue({ line_id: row.dataset.lineId, quantity: value, mode: "set", source: "manual" }, { row })
    this.checkFarOff(row.dataset.lineId, value)
  }

  // The far-off question needs the count's lines (what's expected), which load just after the page opens. A number
  // entered before they're here is checked once they are, so the question comes a moment late rather than not at all.
  checkFarOff(lineId, value) {
    const check = () => {
      const note = this.farOffNote(this.lines.find(l => String(l.id) === String(lineId)), value)
      note ? this.warn(note) : this.unwarn()
    }
    this.farOffLater = this.lines ? null : check
    if (this.lines) check()
  }

  // Keyboard batch entry: type a number, press Enter, land on the next row.
  commitAndNext(event) {
    event.preventDefault()
    this.commit(event)
    const inputs = this.inputTargets
    const next = inputs[inputs.indexOf(event.target) + 1]
    if (next) { next.focus(); next.select() } else { event.target.blur() }
  }

  select(event) { event.target.select() }

  // Typing a number saves it shortly after the typing stops, not only when the field loses focus,
  // so the last line counted gets its tick (and is sent) without tapping somewhere else first.
  commitSoon(event) {
    clearTimeout(this.commitTimer)
    const input = event.target
    this.commitTimer = setTimeout(() => this.commit({ target: input }), 1200)
  }

  // "Done counting": send whatever is still waiting on this device first, or it would arrive after
  // counting closed and be refused. Then ask with today's numbers, not the ones from page load.
  async finish(event) {
    event.preventDefault()
    if (this.finishing) return
    this.finishing = true
    const button = event.currentTarget
    button.disabled = true // sending can take a moment on a slow connection; one tap is enough
    try {
      clearTimeout(this.commitTimer)
      const active = document.activeElement
      if (active && this.inputTargets.includes(active)) this.commit({ target: active })
      await this.saving // or a number typed just before would be missed, and the question would say it isn't counted
      await this.flush()
      const waiting = (await this.outbox.pending()).filter(op => op.countId === this.countIdValue)
      if (waiting.length || this.offlineView()) {
        // No connection: finished on this device, and sent after what's waiting (ADR-057). Asked as online, with
        // what's counted on the device (the whole count's, when all of it is here).
        const lines = this.lines ? await this.deviceLines() : []
        if (lines.length && lines.length === this.snapshot?.progress?.total) this.syncCounts(lines.filter(l => l.status === "counted").length, lines.length)
        const question = button.form.dataset.turboConfirm
        if (question && !window.confirm(question)) return
        await this.finishOffline()
        return
      }
      if (this.hasProgressTarget) this.syncCounts(Number(this.progressTarget.dataset.counted), Number(this.progressTarget.dataset.total))
      button.disabled = false
      button.form.requestSubmit(button)
    } finally {
      button.disabled = false
      this.finishing = false
    }
  }

  // ---- a barcode in a count box (ADR-091) ----------------------------------------

  // A number in a count box that looks like a barcode rather than how many: a hand scanner the page didn't take for one
  // (a slow Bluetooth scanner, say) types its code into the box with the cursor. Only digits, at least 4, and the
  // barcode of something on this count, or too big to be a count, or starting with 0 (nobody counts "0042").
  // A number typed with commas (250,000) is never asked about.
  barcodeLike(raw) {
    if (!/^\d{4,}$/.test(raw)) return null
    const known = this.linesForCode(raw)[0]
    if (!known && Number(raw) <= MAX_COUNT && !raw.startsWith("0")) return null
    return { name: known?.item_name, fits: Number(raw) <= MAX_COUNT }
  }

  // True when the number is asked about instead of saved: the box goes back to what it had, and a question under it
  // offers to count the code as a scan, or, when it could be a count, to save it after all. Nothing a scanner types
  // can answer it: Enter doesn't, and focus stays where it was.
  barcodeAsked(raw, input, after, { packs = false, lineId = null, box = "" } = {}) {
    const like = this.barcodeLike(raw)
    if (!like || input.dataset.barcodeOk === raw) {
      delete input.dataset.barcodeOk
      if (this.barcodeAsk?.input === input) this.dropBarcodeQuestion()
      return false
    }
    clearTimeout(this.commitTimer)
    input.value = input.dataset.committed ?? input.defaultValue
    this.dropBarcodeQuestion()
    const said = like.name ? `${raw} is the barcode of ${like.name}, so it wasn't saved as the count.`
      : `${raw} looks like a barcode, not a count, so it wasn't saved.`
    const question = el("div", { class: `px-4 py-3 bg-warning-soft text-left ${box}`, role: "alert", "data-role": "barcode-question" },
      el("p", { class: "text-[15px] font-medium text-warning break-words" }, said),
      el("div", { class: "mt-2 flex flex-wrap gap-2" },
        el("button", { type: "button", class: "btn-primary btn-sm", "data-action": "count-session#barcodeScan" }, "Count it as a scan"),
        like.fits && !packs && el("button", { type: "button", class: "btn-secondary btn-sm", "data-action": "count-session#barcodeSave" }, "Save it as the count")))
    after.after(question)
    this.barcodeAsk = { raw, input, lineId }
    scanFeedback(false, input.closest("[data-line-id]"))
    return true
  }

  // Counted as if scanned: through the scan path, so it finds the item the code belongs to (or asks about a new one).
  barcodeScan() {
    const ask = this.barcodeAsk
    this.dropBarcodeQuestion()
    if (ask) handIn({ code: ask.raw, source: "hand" })
  }

  // It really is that many: saved the way it was entered. One at a time, only while that item is still showing.
  barcodeSave() {
    const ask = this.barcodeAsk
    this.dropBarcodeQuestion()
    if (!ask?.input.isConnected) return
    const form = ask.input.closest("[data-role='type']")
    if (form && String(this.tallyLine?.id) !== String(ask.lineId)) return
    ask.input.value = ask.raw
    ask.input.dataset.barcodeOk = ask.raw
    form ? form.requestSubmit() : this.commit({ target: ask.input })
  }

  dropBarcodeQuestion() {
    this.element.querySelectorAll("[data-role='barcode-question']").forEach(question => question.remove())
    this.barcodeAsk = null
  }

  // ---- packs (ADR-026) ----------------------------------------------------------

  // Sum of packs × size plus loose units; null when nothing is entered, NaN when something isn't a number.
  packSum(panel) {
    let total = 0, any = false
    for (const input of panel.querySelectorAll("input[data-pack-id]")) {
      const value = input.value.trim().replace(/,/g, "")
      if (value === "") continue
      if (!/^\d+(\.\d+)?$/.test(value)) return NaN
      total += parseFloat(value) * parseFloat(input.dataset.packQuantity)
      any = true
    }
    return any ? total : null
  }

  packTotal(event) {
    const panel = event.target.closest("[data-role='packs']")
    const total = this.packSum(panel)
    panel.querySelector("[data-role='pack-total']").textContent = total === null || Number.isNaN(total) ? "" : `= ${this.format(total)} ${panel.dataset.unit}`
  }

  commitPacks(event) {
    event.preventDefault()
    const row = event.target.closest("[data-line-id]")
    const panel = event.target.closest("[data-role='packs']")
    const total = this.packSum(panel)
    if (total === null) { this.say("Enter how many packs you counted", false); return }
    if (Number.isNaN(total)) { this.say("Enter numbers like 12 or 2.5", false); scanFeedback(false, row); return }
    for (const box of panel.querySelectorAll("input[data-pack-id]")) {
      if (this.barcodeAsked(box.value.trim(), box, panel, { packs: true })) return
    }
    const packs = {}
    for (const input of panel.querySelectorAll("input[data-pack-id]")) {
      const value = input.value.trim().replace(/,/g, "")
      if (value !== "") packs[input.dataset.packId] = value
      input.value = ""
    }
    const input = row.querySelector("[data-count-session-target='input']")
    input.value = this.format(total)
    input.dataset.committed = input.value
    panel.querySelector("[data-role='pack-total']").textContent = ""
    panel.closest("details").open = false
    this.enqueue({ line_id: row.dataset.lineId, quantity: String(total), mode: "set", packs, source: "manual" }, { row })
  }

  // All locations is asked for by name (location_id=all): without a place, the page opens where this person last counted.
  changeLocation() {
    const id = this.locationTarget.value
    const url = new URL(window.location.href)
    url.searchParams.set("location_id", id || "all")
    url.searchParams.delete("page")
    window.Turbo.visit(url.toString(), { action: "replace" })
  }

  // The picker says, when there is one: blank is All locations, even on a page that opened at a place.
  currentLocationId() {
    if (this.hasLocationTarget && this.locationTarget.tagName === "SELECT") return this.locationTarget.value || null
    return (this.hasLocationTarget && this.locationTarget.value) || (this.locationIdValue || null)
  }

  // The place the list and the counter show: the address's, or the one the page opened on (where this person last
  // counted, StockCountsController#last_counted_place). "" for all of them.
  placeParam() {
    const value = new URL(window.location.href).searchParams.get("location_id")
    if (value === "all") return ""
    return value || (this.locationIdValue ? String(this.locationIdValue) : "")
  }

  // ---- sync -----------------------------------------------------------------

  async enqueue(body, { row = null, label = null } = {}) {
    const op = {
      id: uuid(), url: this.entriesUrlValue, countId: this.countIdValue, countName: this.countNameValue,
      label: label || this.lineName(body.line_id, row), // to say what it was if it's refused
      body: { ...body, client_uuid: null, recorded_at: new Date().toISOString() }
    }
    op.body.client_uuid = op.id
    // Done counting waits for this (finish): a number typed a moment before may still be going into the outbox.
    const saved = this.outbox.put(op)
    this.saving = Promise.allSettled([ this.saving, saved ])
    await saved
    window.MagpieNative?.enqueue?.({
      id: op.id, type: "count_entry.create", recorded_at: op.body.recorded_at,
      payload: { count_id: this.countIdValue, line_id: body.line_id, location_id: body.location_id, code: body.code, quantity: body.quantity, mode: body.mode, packs: body.packs }
    })
    if (row) this.markRow(row, "saving")
    this.setSync("saving")
    this.flush()
    return op
  }

  async flush() {
    if (!navigator.onLine) { this.refreshSyncState(); return }
    await this.outbox.flush(
      // Entries that sat in the outbox use their device timestamp (skew-corrected on the server).
      (op) => op.kind === "submit" ? this.sendSubmit(op)
        : postJSON(op.url, { ...op.body, sent_at: new Date().toISOString(), source: (op.attempts > 0 || Date.now() - op.createdAt > 3000) ? "offline" : op.body.source }),
      (op, state, data) => this.applyResult(op, state, data)
    )
    this.refreshSyncState()
    this.retrySoon()
  }

  // Back online: send what's waiting now. The connection often isn't usable the
  // moment the device says it is, so a failed send is retried after 1, 2, 4 and
  // 8 seconds before falling back to the 15-second timer.
  reconnected() {
    this.retryDelay = 0
    this.flush()
  }

  retrySoon() {
    clearTimeout(this.retryTimer)
    if (!this.networkFailed || !navigator.onLine) { this.retryDelay = 0; return }
    this.retryDelay = this.retryDelay ? this.retryDelay * 2 : 1000
    if (this.retryDelay <= 8000) this.retryTimer = setTimeout(() => this.flush(), this.retryDelay)
  }

  applyResult(op, state, data) {
    this.tapeResult(op, state, data)
    if (state === "waiting") this.networkFailed = true
    if (state === "synced" || state === "conflict") { this.networkFailed = false; this.reached() }
    if (op.countId !== this.countIdValue) return
    if (op.kind === "submit") return this.submitResult(state, data)
    if (state === "synced" && data) {
      if (data.line) this.rememberLine(data.line)
      if (data.progress) this.updateProgress(data.progress)
      if (data.line) this.tallySynced(op, data.line)
      if (data.status === "ok" && data.line && op.body.lot_number && !this.findRow(data.line.id)) {
        // A lot new to this place: its line isn't on the page yet.
        this.showNewLine(`${data.line.item_name} · lot ${op.body.lot_number} · ${data.line.location_name}: ${data.line.display}`)
      } else if (data.status === "ok" && data.line) {
        this.updateRow(data.line)
        if (op.body.source === "scan" && !op.body.line_id) this.showLine(this.findRow(data.line.id)) // not known here before
        if (op.body.source === "scan" || op.body.lot_number) {
          if (op.body.source === "scan") this.scanResult(true)
          if (!this.justScannedByHead()) scanFeedback(true, this.findRow(data.line.id))
          this.say(`${data.line.item_name} · ${data.line.location_name}: ${data.line.display}${data.packs ? ` (+${data.packs})` : ""}${data.line.added ? " (new here)" : ""}`, true)
        }
      } else if (data.status === "unknown") {
        this.scanResult(false)
        scanFeedback(false, this.hasListTarget ? this.listTarget : null)
        this.say(data.message, false)
        this.reloadFoundCodes()
      } else if (data.status === "location" && data.location) {
        this.say(`Now counting at ${data.location.name}`, true)
        if (this.hasLocationTarget && this.locationTarget.options && [...this.locationTarget.options].some(o => o.value === String(data.location.id))) {
          this.locationTarget.value = String(data.location.id)
        }
      }
    } else if (state === "conflict" && data?.status === "lot_needed") {
      // Not refused: Magpie needs to know which lot. Ask, then send it again with the lot number.
      this.outbox.remove(op.id).then(() => this.refreshSyncState())
      scanFeedback(false)
      this.askLot(data, op)
    } else if (state === "conflict") {
      scanFeedback(false)
      this.say(data?.message || "That entry couldn't be saved.", false)
      const row = op.body?.line_id && this.findRow(op.body.line_id) // no longer saving: back to what the server has
      if (row) this.markRow(row, row.dataset.status === "counted" ? "counted" : "")
    }
  }

  // ---- offline ----------------------------------------------------------------

  // No connection: the device says so, sending just failed, or the service worker answered with the page's stored
  // copy (data-offline-copy on <body>, pwa/service-worker.js).
  offlineView() {
    return !navigator.onLine || !!this.networkFailed || document.body.hasAttribute("data-offline-copy")
  }

  // The server answered: a stored copy on screen is now just this page.
  reached() { serverReached() }

  // Offline, a tab, a place, a search or another page of this count is drawn here instead of fetched.
  beforeVisit(event) {
    if (!this.lines || !this.hasIconsTarget || !this.offlineView()) return
    const url = new URL(event.detail.url, window.location.href)
    if (url.origin !== window.location.origin || url.pathname !== window.location.pathname) return
    event.preventDefault()
    const { navigator } = window.Turbo
    navigator.history.replace(url, navigator.restorationIdentifier)
    this.renderOffline()
  }

  // A refresh in place (the native apps) answered with the stored copy: draw the view asked for again.
  pageRendered() {
    if (this.element.isConnected && this.lines && this.offlineView()) this.renderOffline()
  }

  async renderOffline() {
    if (!this.lines || !this.hasLinesTarget || !this.hasIconsTarget) return
    // Only the latest drawing is drawn, for the address as it is once what's waiting on the device has been read. One
    // started earlier (the page opening, a refresh) could otherwise finish after a tab tapped meanwhile and draw the
    // view the address had before it: "To count" in the address and every line on the screen.
    const drawing = this.offlineDrawing = (this.offlineDrawing || 0) + 1
    const pending = (await this.outbox.pending()).filter(op => op.countId === this.countIdValue)
    if (drawing !== this.offlineDrawing || !this.element.isConnected) return
    const params = new URL(window.location.href).searchParams
    const filter = params.get("filter") || ""
    const q = (params.get("q") || "").trim()
    const locationId = this.placeParam()
    const lines = currentLines(this.lines, pending)

    // The progress card and tabs, from the lines here. A person counting only some places has only theirs on the
    // device, so the card (the whole count's) stays as it was.
    const counted = lines.filter(line => line.status === "counted").length
    if (lines.length === this.snapshot?.progress?.total) {
      this.updateProgress({ counted, total: lines.length, percent: lines.length ? Math.round(counted * 100 / lines.length) : 0 })
    } else {
      this.syncCounts(counted, lines.length)
    }
    this.syncControls({ filter, q, locationId })

    // Where each line is, as the page names it: counting at a place, its own name or the path inside it.
    const place = locationId || (this.hasLocationTarget && this.locationTarget.tagName === "INPUT" ? this.locationTarget.value : "")
    const placePath = this.hasLocationTarget && this.locationTarget.tagName === "SELECT"
      ? [...this.locationTarget.options].find(o => o.value === String(place))?.textContent.trim()
      : lines.find(line => String(line.location_id) === String(place))?.location_path
    this.offlineWhere = (line) => {
      const path = line.location_path || ""
      if (!place) return path
      if (String(line.location_id) === String(place)) return path.split(" › ").at(-1)
      return placePath && path.startsWith(`${placePath} › `) ? path.slice(placePath.length + 3) : path
    }

    this.offlineLines = linesFor(lines, { filter, q, locationId })
    this.renderTally()
    if (this.offlineLines.length === 0) {
      this.linesTarget.replaceChildren(
        filter === "todo" && !q ? emptyState("Everything here is counted", "Nice. Check the list if you like, then press Done counting.", { magpie: true })
          : q || filter ? emptyState("Nothing matches", "Try a different search or filter.")
            : emptyState("Nothing to count here", "Items you scan that belong in this count will appear here."))
      return
    }
    const list = el("div", { class: "card overflow-hidden divide-line", "data-count-session-target": "list" })
    this.linesTarget.replaceChildren(list)
    this.showOfflineLines(list, 0)
  }

  // A page of lines at a time, as online, with a button for the next instead of a page of its own.
  showOfflineLines(list, from) {
    const icon = name => this.iconsTarget.content.querySelector(`[data-icon="${name}"] svg`)?.cloneNode(true) || ""
    for (const line of this.offlineLines.slice(from, from + PER_PAGE)) {
      const row = lineRow(line, { blind: !!this.snapshot?.blind, where: this.offlineWhere(line), icon })
      if (line.status === "counted") this.markRow(row, "counted")
      list.append(row)
    }
    this.linesTarget.querySelector("[data-role='more']")?.remove()
    const left = this.offlineLines.length - from - PER_PAGE
    if (left <= 0) return
    const button = el("button", { type: "button", class: "btn-outline btn-sm" }, `Show ${Math.min(left, PER_PAGE)} more (${left.toLocaleString()} left)`)
    button.addEventListener("click", () => this.showOfflineLines(list, from + PER_PAGE))
    this.linesTarget.append(el("div", { class: "mt-4 flex justify-center", "data-role": "more" }, button))
  }

  // The tabs, search and place, in step with the address (the stored copy may be of another view).
  syncControls({ filter, q, locationId }) {
    this.element.querySelectorAll("[role='group'][aria-label='Show'] a").forEach(link => {
      const url = new URL(window.location.href)
      const value = new URL(link.href, window.location.href).searchParams.get("filter") || ""
      url.searchParams.delete("page")
      if (value) url.searchParams.set("filter", value); else url.searchParams.delete("filter")
      link.href = url.pathname + url.search
      link.setAttribute("aria-current", String(value === filter))
    })
    const search = this.element.querySelector("input[name='q']")
    if (search && document.activeElement !== search) search.value = q
    const hidden = this.element.querySelector("input[type='hidden'][name='location_id']")
    if (hidden) hidden.value = locationId || (new URL(window.location.href).searchParams.get("location_id") === "all" ? "all" : "")
    if (this.hasLocationTarget && this.locationTarget.tagName === "SELECT") this.locationTarget.value = locationId
  }

  // ---- one item at a time, or the list ----------------------------------------

  // Touch screens (phones, tablets) start with one item at a time and remember a switch to the list. A computer with
  // a mouse or trackpad always opens on the list; one at a time is a click away.
  setupMode() {
    if (!this.hasTallyTemplateTarget || !this.hasTallyTarget) return
    this.touch = !!window.matchMedia?.("(pointer: coarse)").matches
    let stored = null
    if (this.touch) try { stored = localStorage.getItem(MODE_KEY) } catch {}
    this.mode = ["tally", "list"].includes(stored) ? stored : (this.touch ? "tally" : "list")
    if (this.hasModeBarTarget) this.modeBarTarget.hidden = false
    this.tallyScroll = true
    this.drawSound()
    this.applyMode()
  }

  // One at a time is drawn from the count's lines on the device. Without them (a first visit that couldn't fetch them),
  // the list from the server, for now.
  noTally() {
    if (this.lines || this.mode !== "tally") return
    this.mode = "list"
    this.applyMode()
  }

  chooseMode(event) {
    this.mode = event.currentTarget.dataset.mode
    if (this.touch) try { localStorage.setItem(MODE_KEY, this.mode) } catch {}
    this.tallyScroll = this.mode === "tally"
    this.applyMode()
    if (this.mode === "list" && this.lines && this.offlineView()) this.renderOffline() // taps made one at a time, offline
  }

  applyMode({ keepNumber = false } = {}) {
    const tally = this.mode === "tally"
    // One at a time shows the save status in the clicker, so the toolbar's copy steps aside (CSS) unless it has
    // something to explain.
    this.element.toggleAttribute("data-tally-mode", tally)
    this.modeButtonTargets.forEach(button => button.setAttribute("aria-pressed", String(button.dataset.mode === this.mode)))
    if (this.hasListViewTarget) this.listViewTarget.hidden = tally
    this.tallyTarget.hidden = !tally
    if (this.hasSoundButtonTarget) this.soundButtonTarget.hidden = !tally
    // The instructions under "How to count", unless a message has taken their place.
    if (this.hasLastTarget) {
      const { listText, tallyText } = this.lastTarget.dataset
      if ([listText, tallyText].includes(this.lastTarget.textContent.trim())) this.lastTarget.textContent = tally ? tallyText : listText
    }
    this.renderTally({ keepNumber })
  }

  // Turbo refreshes this page by morphing it into the server's copy: another place picked under "Counting at" (same
  // address, so Turbo counts it as a refresh), or the count changed for everyone (Counts::Broadcaster.count_updated).
  // That copy opens on the list with the counter empty. The counter is kept as it is, unless the new page has none (the
  // count has finished)...
  keepCounterThroughMorph(event) {
    if (this.tallyItem && event.target === this.tallyTarget && event.detail?.newElement) event.preventDefault()
  }

  // ...and what the server's copy can't know is put back: one at a time or the list, the click sound, the save status.
  morphed() {
    this.syncShown = null
    this.refreshSyncState()
    this.drawSound()
    if (!this.mode || !this.hasTallyTarget) return
    if (this.tallyItem && !this.tallyTarget.contains(this.tallyItem)) this.tallyItem = this.tallyDone = this.tallyLine = null // replaced after all: drawn again
    if (this.tallyId === "end" && this.tallyPlace !== this.placeParam()) this.tallyId = null // done there: this place's first
    if (this.hasModeBarTarget) this.modeBarTarget.hidden = false
    this.applyMode({ keepNumber: true })
  }

  // The lines as this device knows them: the snapshot with what's still waiting to be sent on top.
  async deviceLines() {
    const pending = (await this.outbox.pending()).filter(op => op.countId === this.countIdValue)
    return currentLines(this.lines || [], pending)
  }

  async renderTally({ focus = false, keepNumber = false } = {}) {
    if (this.mode !== "tally" || !this.hasTallyTarget || !this.lines) return
    const lines = await this.deviceLines()
    this.tallyPlace = this.placeParam()
    this.tallyOrder = walkOrder(lines, this.tallyPlace)
    if (!this.tallyItem) {
      this.tallyTarget.replaceChildren(this.tallyTemplateTarget.content.cloneNode(true))
      this.tallyItem = this.tallyTarget.querySelector("[data-role='tally-item']")
      this.tallyDone = this.tallyTarget.querySelector("[data-role='tally-done']")
      this.mirrorSync()
      if (this.hasProgressTarget) this.syncCounts(Number(this.progressTarget.dataset.counted), Number(this.progressTarget.dataset.total))
    }
    if (this.tallyId === "end") return this.showTallyDone(focus)
    let line = this.tallyOrder.find(l => String(l.id) === String(this.tallyId))
    if (!line) line = this.tallyOrder.find(l => l.status !== "counted")
    if (!line) return this.showTallyDone(focus)
    const sameLine = this.tallyLine && String(this.tallyLine.id) === String(line.id)
    this.tallyId = line.id
    this.drawTally(line, { focus, keepNumber: keepNumber && sameLine })
  }

  drawTally(line, { focus = false, keepNumber = false } = {}) {
    const part = role => this.tallyItem.querySelector(`[data-role='${role}']`)
    const newLine = !this.tallyLine || String(this.tallyLine.id) !== String(line.id)
    if (newLine) this.tallyUnit = "each"
    if (newLine && this.barcodeAsk?.lineId) this.dropBarcodeQuestion() // asked about the item before
    this.tallyLine = line
    this.tallyItem.hidden = false
    this.tallyDone.hidden = true

    this.drawPosition()
    part("back").hidden = this.tallyOrder.indexOf(line) <= 0
    const icon = this.hasIconsTarget ? this.iconsTarget.content.querySelector(`[data-icon="${line.equipment ? "wrench" : "package"}"] svg`)?.cloneNode(true) : null
    part("thumb").replaceChildren(...(icon ? [icon] : []))
    part("name").textContent = line.item_name
    part("where").textContent = [line.location_path, line.lot_number ? `lot ${line.lot_number}` : null,
      line.added ? "found during count" : null, line.status === "recount" ? "recount" : null].filter(Boolean).join(" · ")
    const expected = part("expected")
    const showExpected = !this.snapshot?.blind && line.expected_quantity !== undefined && line.expected_quantity !== null
    expected.hidden = !showExpected
    expected.textContent = showExpected ? `Expected ${quantityText(line.expected_quantity, line)} when counting began` : ""

    // Packs (ADR-026): +1 counts one of the pack chosen here.
    const packs = line.serialized ? [] : (line.packs || [])
    if (!packs.some(pack => String(pack.id) === this.tallyUnit)) this.tallyUnit = "each"
    part("units-wrap").hidden = packs.length === 0
    // A slide switch: its knob sits under the unit chosen (--i of --n).
    const units = [{ id: "each", label: line.unit ? `Each (${line.unit})` : "Each" }, ...packs]
    const switcher = part("units")
    switcher.style.setProperty("--n", units.length)
    switcher.style.setProperty("--i", Math.max(0, units.findIndex(unit => String(unit.id) === this.tallyUnit)))
    switcher.replaceChildren(...units.map(unit => el("button", { type: "button", "aria-pressed": String(String(unit.id) === this.tallyUnit),
      "data-unit": unit.id, "data-action": "count-session#tallyUnitChosen" }, unit.label)))
    const pack = this.tallyPack()
    const plus = part("plus-label")
    plus.textContent = pack ? `+1 ${pack.name}` : "+1"
    plus.classList.toggle("text-[30px]", !pack)
    plus.classList.toggle("text-[16px]", !!pack)
    part("minus").setAttribute("aria-label", pack ? `One ${pack.name} less` : "One less")
    for (const [role, sign] of [["plus-ten", "+"], ["minus-ten", "−"]]) {
      if (pack) part(role).setAttribute("aria-label", `${sign}10 ${pack.name}`)
      else part(role).removeAttribute("aria-label")
    }
    const total = part("type").querySelector("label")
    total.textContent = `How many in all${line.unit ? ` (${line.unit})` : ""}?`
    if (newLine) { this.tallyTypeClose(); part("message").textContent = "" }

    if (!keepNumber) this.tallyShown = line.counted_quantity === null || line.counted_quantity === undefined ? null : parseFloat(line.counted_quantity)
    this.drawNumber()
    this.showTallyMoves(line.status === "counted" || this.tallyShown !== null)
    if (focus) part("name").focus({ preventScroll: true })
    this.placeTally(focus)
  }

  // On a phone the counter goes to the top of the screen, the first time it's shown and after Next or Back, so the
  // number, the plunger and Next all fit above the tab bar. On a bigger screen it's only brought into view after a move.
  // Nothing to count yet: where to count, above it, stays in view.
  placeTally(focus, { empty = false } = {}) {
    const phone = window.innerWidth < 640
    const first = this.tallyScroll && phone && !empty
    this.tallyScroll = false
    if (focus || first) this.tallyTarget.scrollIntoView({ block: phone ? "start" : "nearest" })
  }

  // "Item 3 of 15 · 12 to go", from the lines here as this device knows them.
  drawPosition() {
    const order = this.tallyOrder || []
    const index = order.indexOf(this.tallyLine)
    const left = order.filter(l => l.status !== "counted").length
    this.tallyItem.querySelector("[data-role='position']").textContent =
      `Item ${(index + 1).toLocaleString()} of ${order.length.toLocaleString()} · ${left.toLocaleString()} to go`
  }

  // Counted on this device: the item stops being one "to go" before the server has answered.
  markTallied() {
    if (!this.tallyLine) return
    this.tallyLine.status = "counted"
    this.drawPosition()
    this.showTallyMoves(true)
  }

  // The window of digit wheels: each rolls to its digit, the zeros in front stay dark. A number with decimals, or
  // past four digits, is shown as it is.
  drawNumber() {
    const wheels = this.tallyItem.querySelector("[data-role='wheels']")
    const value = this.tallyShown ?? 0
    wheels.dataset.value = this.tallyShown === null ? "" : this.format(value)
    drawWheels(wheels, value, this.format(value), this.tallyShown !== null)
    takeOffAt(this.tallyItem.querySelectorAll("[data-take-off]"), this.tallyShown)
    const packs = this.tallyLine?.serialized ? [] : (this.tallyLine?.packs || [])
    const biggest = [...packs].sort((a, b) => parseFloat(b.quantity) - parseFloat(a.quantity))[0]
    const breakdown = this.tallyItem.querySelector("[data-role='breakdown']")
    if (this.tallyShown === null) breakdown.textContent = "Not counted yet"
    else if (biggest && this.tallyShown >= parseFloat(biggest.quantity)) {
      const size = parseFloat(biggest.quantity)
      const whole = Math.floor(this.tallyShown / size)
      const rest = Math.round((this.tallyShown - whole * size) * 10000) / 10000
      breakdown.textContent = `${whole.toLocaleString()} × ${biggest.name}${rest ? ` + ${this.format(rest)} loose` : ""}`
    } else breakdown.textContent = ""
  }

  showTallyMoves(counted) {
    this.tallyItem.querySelector("[data-role='not-counted']").hidden = counted
    this.tallyItem.querySelector("[data-role='next']").hidden = !counted
  }

  tallyPack() {
    if (this.tallyUnit === "each" || !this.tallyLine) return null
    return (this.tallyLine.packs || []).find(pack => String(pack.id) === this.tallyUnit) || null
  }

  tallyUnitChosen(event) {
    this.tallyUnit = event.currentTarget.dataset.unit
    this.drawTally(this.tallyLine, { keepNumber: true })
    this.tallyItem.querySelector(`[data-unit="${this.tallyUnit}"]`)?.focus()
  }

  tallyPlus() { this.tallyStep(1) }
  tallyMinus() { this.tallyStep(-1) }
  tallyPlusTen() { this.tallyStep(1, 10) }
  tallyMinusTen() { this.tallyStep(-1, 10) }

  // One (or ten) of the unit chosen: each, or a pack. Ten less than there are goes to zero.
  tallyStep(direction, times = 1, { quiet = false } = {}) {
    const line = this.tallyLine
    if (!line || this.finishedShown) return
    this.forgetScan()
    const pack = this.tallyPack()
    let step = (pack ? parseFloat(pack.quantity) : 1) * times
    const current = this.tallyShown ?? 0
    if (direction < 0 && current <= 0) return
    if (direction < 0 && current < step) {
      if (times === 1) { this.say(`That's less than one ${pack.name}. Switch to Each to take some off.`, false); return }
      step = current
    }
    this.tallyShown = current + direction * step
    this.drawNumber()
    this.ribAt = (this.ribAt || 0) + direction * times * RIB
    this.turnRibs(this.ribAt)
    this.markTallied()
    if (!quiet) this.buzz()
    this.announceSoon()
    const body = { line_id: line.id, quantity: this.format(direction * step), mode: "add", source: "manual" }
    if (pack && direction > 0) body.packs = { [pack.id]: String(times) } // kept on the entry as "1 box"; the server works out the total
    this.enqueue(body, { row: this.findRow(line.id), label: line.item_name })
  }

  // "None here": counted as zero, then on to the next.
  async tallyNone() {
    const line = this.tallyLine
    if (!line) return
    this.forgetScan()
    this.tallyShown = 0
    this.markTallied()
    await this.enqueue({ line_id: line.id, quantity: "0", mode: "set", source: "manual" }, { row: this.findRow(line.id), label: line.item_name })
    this.tallyNext()
  }

  tallyTyped(event) {
    event.preventDefault()
    this.forgetScan()
    const line = this.tallyLine
    const input = event.target.elements.quantity
    const value = input.value.trim().replace(/,/g, "")
    if (!line || value === "") return
    if (!/^\d+(\.\d+)?$/.test(value)) { this.say("Enter a number like 12 or 2.5", false); input.focus(); return }
    if (this.barcodeAsked(input.value.trim(), input, event.target, { lineId: line.id, box: "rounded-xl mt-3" })) { input.focus(); return }
    const before = this.tallyShown ?? 0
    this.tallyShown = parseFloat(value)
    this.drawNumber()
    this.markTallied()
    this.announceSoon()
    this.tallyTypeClose()
    this.enqueue({ line_id: line.id, quantity: value, mode: "set", source: "manual" }, { row: this.findRow(line.id), label: line.item_name })
    this.tallyItem.querySelector("[data-role='next']").focus()
    const note = this.farOffNote(line, value)
    note ? this.warn(note) : this.unwarn()
  }

  // "That's a lot more than the 2 ea expected — right?" for a typed number far from what was expected; it's saved
  // all the same. Blind counts never show it: the expected number stays hidden, and the review flags the line instead.
  farOffNote(line, value) {
    if (!line || this.snapshot?.blind || line.expected_quantity === null || line.expected_quantity === undefined) return null
    const expected = Number(line.expected_quantity)
    const counted = Number(value)
    if (!Number.isFinite(expected) || !Number.isFinite(counted) || Math.abs(counted - expected) < FAR_GAP) return null
    if (expected === 0) return `None were expected here. Is ${quantityText(counted, line)} right?`
    if (counted >= expected * FAR_RATIO) return `That's a lot more than the ${quantityText(expected, line)} expected — right?`
    if (counted * FAR_RATIO <= expected) return `That's a lot fewer than the ${quantityText(expected, line)} expected — right?`
    return null
  }

  // Typing the number: from the keyboard key, or by tapping the number. Closing puts focus back on the key.
  tallyTypeOpen() {
    const form = this.tallyItem?.querySelector("[data-role='type']")
    if (!form || !this.tallyLine) return
    form.hidden = false
    this.tallyItem.querySelector("[data-role='type-key']").setAttribute("aria-expanded", "true")
    form.querySelector("input").focus()
  }

  tallyTypeClose(event) {
    const form = this.tallyItem?.querySelector("[data-role='type']")
    if (!form) return
    form.hidden = true
    form.querySelector("input").value = ""
    const key = this.tallyItem.querySelector("[data-role='type-key']")
    key.setAttribute("aria-expanded", "false")
    if (event) key.focus()
  }

  // The thumbwheel, dragged: one step for each rib that passes under the finger, rolled into the number as it turns
  // and sent as one entry when it's let go (one less than there are stops at zero). A drag the browser takes over for
  // scrolling counts nothing. Pointer only: −1, +1, ±10 and typing do the same from the keyboard.
  wheelGrab(event) {
    if (!this.tallyLine || this.finishedShown || event.button > 0) return
    event.currentTarget.setPointerCapture?.(event.pointerId)
    const pack = this.tallyPack()
    this.wheel = { x: event.clientX, steps: 0, shown: this.tallyShown, rib: this.ribAt || 0, size: pack ? parseFloat(pack.quantity) : 1 }
  }

  wheelDrag(event) {
    const wheel = this.wheel
    if (!wheel) return
    const moved = event.clientX - wheel.x
    const from = wheel.shown ?? 0
    this.turnRibs(wheel.rib + moved, { dragging: true })
    const steps = Math.max(Math.round(moved / RIB), -Math.ceil(from / wheel.size))
    if (steps === wheel.steps) return
    wheel.steps = steps
    this.tallyShown = steps === 0 ? wheel.shown : Math.max(0, from + steps * wheel.size)
    this.drawNumber()
    this.buzz()
  }

  wheelLetGo() {
    const wheel = this.wheel
    if (!wheel) return
    this.wheel = null
    this.tallyShown = wheel.shown
    if (wheel.steps) this.tallyStep(Math.sign(wheel.steps), Math.abs(wheel.steps), { quiet: true })
    this.drawNumber()
    this.turnRibs(this.ribAt || 0)
  }

  wheelCancel() {
    if (!this.wheel) return
    this.tallyShown = this.wheel.shown
    this.wheel = null
    this.drawNumber()
    this.turnRibs(this.ribAt || 0)
  }

  turnRibs(px, { dragging = false } = {}) {
    const ribs = this.tallyItem?.querySelector("[data-role='ribs']")
    if (!ribs) return
    ribs.classList.toggle("is-dragging", dragging)
    ribs.style.setProperty("--ribs", `${px}px`)
  }

  // The next item still to count after this one, or the end of the list.
  async tallyNext() {
    this.forgetScan()
    const order = this.tallyOrder || []
    const at = order.findIndex(l => String(l.id) === String(this.tallyId))
    const next = order.slice(at + 1).find(l => l.status !== "counted" && String(l.id) !== String(this.tallyId))
    this.tallyId = next ? next.id : "end"
    await this.renderTally({ focus: true })
  }

  async tallyBack() {
    this.forgetScan()
    const order = this.tallyOrder || []
    const at = this.tallyId === "end" ? order.length : order.findIndex(l => String(l.id) === String(this.tallyId))
    if (at <= 0) return
    this.tallyId = order[at - 1].id
    await this.renderTally({ focus: true })
  }

  // The items skipped on the way, from the first.
  async tallySkipped() {
    this.tallyId = null
    await this.renderTally({ focus: true })
  }

  // ---- the scanner heads (ADR-070, ADR-083) -----------------------------------
  // The counter has one, and the list another at its top (only one is shown at a time). Both count a scan the same way
  // (#scanned) and share the tape. While the counter's is open the counter is compact (CSS, data-scanning): Next moves
  // beside SCAN, and the message says every scan is already saved, so Next only goes on to the next item still to count.
  counterHead(event) { return !!event?.target?.closest?.("[data-role='tally-item']") }

  headOpened(event) {
    if (!this.counterHead(event)) return
    this.scanning = true
    this.tallyItem?.setAttribute("data-scanning", "")
    this.showUndo(!!this.lastScan)
    // On a phone, the compact counter at the top of the screen: camera to Next in one view.
    if (window.innerWidth < 640) this.tallyTarget.scrollIntoView({ block: "start", behavior: "smooth" })
    this.say("Every scan is saved as you go. Next only moves on to the next item to count.", true)
  }

  headClosed(event) {
    if (!this.counterHead(event)) return
    this.scanning = false
    this.tallyItem?.removeAttribute("data-scanning")
    this.showUndo(!!this.lastScan)
  }

  online() { return navigator.onLine && !this.networkFailed }

  // The scan tape: the last scan, what it came to and whether it's saved.
  tapeAdd(row) {
    this.tape = [row]
    this.drawTape()
    // The tape under the list's window may have just appeared, making the scanner taller: the line stays in view under
    // it, and SCAN above the tab bar.
    if (this.mode === "tally") return
    const line = row.lineId && this.findRow(row.lineId)
    line?.offsetParent ? this.scrollToLine(line) : this.keepListHeadInView()
  }

  tapeResult(op, state, data) {
    const row = this.tape?.find(r => r.opId === op.id)
    if (!row) return
    if (state === "synced" && data?.status === "unknown") Object.assign(row, { state: "new", name: `New code ${op.body.code}` })
    else if (state === "synced" && data?.line) {
      const counted = parseFloat(data.line.counted_quantity)
      Object.assign(row, { state: "saved", lineId: data.line.id, name: data.line.item_name, quantity: Number.isNaN(counted) ? row.quantity : counted })
    } else if (state === "synced") row.state = "saved"
    else if (state === "waiting") row.state = "device"
    else if (state === "conflict" && data?.status !== "lot_needed") row.state = "refused"
    this.drawTape()
  }

  // On the counter's head and the list's.
  drawTape() {
    this.element.querySelectorAll("[data-role='tape']").forEach(tape => this.drawTapeOn(tape))
  }

  drawTapeOn(tape) {
    const rows = this.tape || []
    tape.hidden = rows.length === 0
    const words = { saving: "Saving", saved: "✓ Saved", device: "On phone", new: "New code", refused: "Not saved" }
    const marks = { saving: "…", saved: "✓", device: "⌂", new: "?", refused: "!" }
    tape.replaceChildren(...rows.map(row => {
      const jump = { type: "button", class: "head-tape-jump", "data-action": "count-session#tapeJump" }
      if (row.lineId) jump["data-line-id"] = row.lineId
      else jump.disabled = ""
      const undoable = this.lastScan && String(this.lastScan.lineId) === String(row.lineId)
      // With Undo beside it, the state is a mark (the word stays for screen readers), so the name keeps its room.
      const state = undoable
        ? [ el("span", { "aria-hidden": "true" }, marks[row.state] || ""), el("span", { class: "sr-only" }, words[row.state] || "") ]
        : [ words[row.state] || "" ]
      return el("li", { class: "head-tape-row" },
        el("button", jump,
          el("span", { class: "head-tape-qty" }, row.quantity === null || row.quantity === undefined ? "" : this.format(row.quantity)),
          el("span", { class: "head-tape-name", title: row.name }, middleTrim(row.name, undoable ? 22 : 34))),
        el("span", { class: "head-tape-state", "data-state": row.state }, ...state),
        undoable ? el("button", { type: "button", class: "head-tape-undo", "data-action": "count-session#tallyUndo", "aria-label": `Undo the scan of ${row.name}` }, "Undo") : null)
    }))
  }

  // Back to a scanned item from the tape: the counter goes to it, or the list to its line.
  tapeJump(event) {
    const lineId = event.currentTarget.dataset.lineId
    if (!lineId) return
    if (this.mode !== "tally") return this.showLine(this.findRow(lineId))
    this.forgetScan()
    this.tallyId = lineId
    this.renderTally({ focus: true })
  }

  // A scan on the list: its line, brought into view and lit up for a moment (under the head, which stays at the top of
  // a phone's screen while the camera is open).
  showLine(row) {
    if (!row || this.mode === "tally" || !row.offsetParent) return
    this.scrollToLine(row)
    row.classList.remove("count-line-scanned")
    void row.offsetWidth
    row.classList.add("count-line-scanned")
  }

  // On a phone or tablet the list's scanner stays at the top of the screen while it's open (application.css): the line
  // goes just under it. Nothing goes under the tab bar.
  scrollToLine(row) {
    const scanner = this.element.querySelector("[data-role='list-scanner']")
    const pinned = scanner && getComputedStyle(scanner).position === "sticky"
    row.style.scrollMarginTop = pinned ? `${scanner.offsetHeight + 16}px` : ""
    row.style.scrollMarginBottom = `${tabBarCover()}px`
    row.scrollIntoView({ block: pinned ? "start" : window.innerWidth < 640 ? "center" : "nearest", behavior: scrolling() })
  }

  // The list's head, open: all of it, SCAN too, in view above the tab bar.
  keepListHeadInView() {
    const head = this.listHead()
    if (!head || head.state === "closed" || !head.element.offsetParent) return
    head.element.style.scrollMarginBottom = `${tabBarCover()}px`
    head.element.scrollIntoView({ block: "nearest", behavior: scrolling() })
  }

  // The list's head (stock_counts/show): Scan to count brings it into view and opens it; Scan the first item, on an empty
  // count, shows the list for it (without changing which view this device opens on).
  listHead() {
    const element = this.element.querySelector("[data-role='list-scanner'] [data-controller~='scan-head']")
    return element && this.application.getControllerForElementAndIdentifier(element, "scan-head")
  }

  scanToCount() {
    const head = this.listHead()
    if (!head) return
    head.open()
    setTimeout(() => this.keepListHeadInView(), 300) // once its window has grown (250 ms, application.css)
  }

  scanFirst() {
    if (this.mode === "tally") {
      this.mode = "list"
      this.applyMode()
    }
    this.scanToCount()
  }

  // Every head's camera off, for a sheet over the page (which lot).
  closeHeads() {
    this.element.querySelectorAll("[data-controller~='scan-head']").forEach(element => {
      this.application.getControllerForElementAndIdentifier(element, "scan-head")?.close()
    })
  }

  // What the counter's scanner says (nothing read, the camera blocked), in the counter's message line.
  headSaid(event) {
    const { message, ok } = event.detail || {}
    if (message) this.say(message, !!ok)
  }

  // Whether a scanned code is in this count: the scanner's light goes green, or amber for a code kept to name later.
  scanResult(known) { window.dispatchEvent(new CustomEvent("count:scan-result", { detail: { known } })) }

  // The scanner head already beeped for its own scans.
  justScannedByHead() { return this.headScanAt && Date.now() - this.headScanAt < 4000 }

  // The last scan, so a scan of the wrong thing can be taken back: it moved the counter to that item.
  rememberScan(scan) {
    this.lastScan = scan
    this.showUndo(this.mode === "tally")
  }

  forgetScan() {
    if (!this.lastScan) return
    this.lastScan = null
    this.showUndo(false)
  }

  showUndo(shown) {
    const undo = this.tallyItem?.querySelector("[data-role='undo']")
    if (undo) undo.hidden = !shown || !!this.scanning // with the scanner open, Undo sits on the tape
    this.drawTape()
  }

  // Takes the scan back off (an entry the other way) and returns to the item the counter was on.
  async tallyUndo() {
    const scan = this.lastScan
    if (!scan) return
    this.forgetScan()
    const row = this.findRow(scan.lineId)
    if (row) {
      const input = row.querySelector("[data-count-session-target='input']")
      input.value = this.format(Math.max(0, (parseFloat(input.value) || 0) - scan.quantity))
    }
    await this.enqueue({ line_id: scan.lineId, quantity: this.format(-scan.quantity), mode: "add", source: "manual" }, { row, label: scan.label })
    if (this.mode === "tally") {
      this.tallyId = scan.from || scan.lineId
      await this.renderTally({ focus: true })
    }
    this.say(`Took that scan of ${scan.label} back off.`, true) // after the move: a new item clears the message line
  }

  // A scan while counting one at a time goes to the item scanned.
  tallyJump(lineId) {
    if (this.mode !== "tally" || !lineId) return
    this.tallyId = lineId
    return this.renderTally()
  }

  // The server's answer for a tap: kept as it is while more taps for the item are still on their way.
  async tallySynced(op, line) {
    if (this.mode !== "tally") return
    if (op.body?.source === "scan") return this.tallyJump(line.id)
    if (String(line.id) !== String(this.tallyId) || this.wheel) return
    const waiting = (await this.outbox.pending()).some(p => p.countId === this.countIdValue && String(p.body?.line_id) === String(line.id))
    if (!waiting) this.renderTally({ keepNumber: false })
  }

  showTallyDone(focus) {
    this.tallyItem.hidden = true
    this.tallyDone.hidden = false
    const order = this.tallyOrder || []
    const left = order.filter(l => l.status !== "counted").length
    const part = role => this.tallyDone.querySelector(`[data-role='${role}']`)
    // Nothing on the list yet: a way to scan instead of a second Done counting (the header has one).
    part("scan-first").hidden = order.length > 0
    part("done-action").hidden = order.length === 0
    if (order.length === 0) {
      part("done-title").textContent = "Start scanning"
      part("done-body").textContent = "Nothing is on the list here yet. Scan each item where it sits: new codes are saved with what you count."
    } else if (left) {
      part("done-title").textContent = "That's the end of the list"
      part("done-body").textContent = `You skipped ${left === 1 ? "1 item" : `${left.toLocaleString()} items`}. Count ${left === 1 ? "it" : "them"} now, or press Done counting.`
    } else {
      part("done-title").textContent = "Everything here is counted"
      part("done-body").textContent = "Check the list if you like, then press Done counting."
    }
    part("skipped").hidden = left === 0
    part("skipped").textContent = left === 1 ? "Count the skipped item" : `Count the ${left.toLocaleString()} skipped`
    if (focus) part("done-title").focus({ preventScroll: true })
    this.placeTally(focus, { empty: order.length === 0 })
  }

  // A light tap in the hand with each count, and the click if it's on (lib/tactile).
  buzz() { buzz() }

  // The click: off until someone turns it on (a back room can be quiet), then remembered on this device.
  get soundOn() {
    if (this._soundOn === undefined) this._soundOn = soundOn()
    return this._soundOn
  }

  toggleSound() {
    this._soundOn = !this.soundOn
    try { localStorage.setItem(SOUND_KEY, this._soundOn ? "on" : "off") } catch {}
    this.drawSound()
    this.click()
  }

  drawSound() {
    if (!this.hasSoundButtonTarget) return
    const button = this.soundButtonTarget
    button.setAttribute("aria-pressed", String(this.soundOn))
    button.querySelector("[data-role='sound-on']").hidden = !this.soundOn
    button.querySelector("[data-role='sound-off']").hidden = this.soundOn
  }

  click() { click() }

  // Screen readers hear the number once the tapping stops, not after every tap.
  announceSoon() {
    clearTimeout(this.announceTimer)
    this.announceTimer = setTimeout(() => {
      const announce = this.tallyItem?.querySelector("[data-role='announce']")
      if (announce) announce.textContent = `${this.format(this.tallyShown ?? 0)} counted`
    }, 700)
  }

  // ---- finishing offline (ADR-057) ----------------------------------------------

  // Kept on the device after the count's entries and handed to the native app's queue too; sent as "count.submit".
  async finishOffline() {
    const id = uuid()
    const recorded_at = new Date().toISOString()
    const payload = { count_id: this.countIdValue }
    await this.outbox.put({ id, kind: "submit", url: this.mutationsUrlValue, countId: this.countIdValue, countName: this.countNameValue,
                            label: `Finish ${this.countNameValue}`, body: { type: "count.submit", payload, recorded_at } })
    try { window.MagpieNative?.enqueue?.({ id, type: "count.submit", payload, recorded_at }) } catch {}
    await this.showFinishedOffline()
    this.refreshSyncState()
    this.flush()
  }

  // The offline operations endpoint (Sync::Mutations), answered as the outbox expects an entry to be.
  async sendSubmit(op) {
    const response = await postJSON(op.url, { mutations: [{ id: op.id, type: op.body.type, payload: op.body.payload, recorded_at: op.body.recorded_at }],
                                              sent_at: new Date().toISOString() })
    const result = response.ok ? response.data?.results?.[0] : null
    if (result?.status === "applied") return { ok: true, status: 200, data: { submitted: true } }
    if (result && ["conflict", "rejected"].includes(result.status)) return { ok: false, status: 409, data: { message: result.message } }
    return response.ok ? { ok: false, status: 503, data: null } : response
  }

  submitResult(state, data) {
    if (state === "synced") {
      window.Turbo.visit(this.finishedUrlValue, { action: "replace" })
    } else if (state === "conflict") {
      this.hideFinishedOffline()
      this.say(data?.message || "Counting couldn't be finished.", false)
    }
  }

  async checkFinishedOffline() {
    if (!this.hasFinishedOfflineTarget) return
    const waiting = (await this.outbox.pending()).some(op => op.kind === "submit" && op.countId === this.countIdValue)
    if (waiting) this.showFinishedOffline()
  }

  async showFinishedOffline() {
    if (!this.hasFinishedOfflineTarget || !this.hasFinishedTemplateTarget) return
    this.finishedShown = true
    this.finishedOfflineTarget.replaceChildren(this.finishedTemplateTarget.content.cloneNode(true))
    const lines = this.lines ? await this.deviceLines() : []
    const counted = lines.filter(line => line.status === "counted").length
    const summary = this.finishedOfflineTarget.querySelector("[data-role='summary']")
    if (summary && lines.length) summary.textContent = `${counted.toLocaleString()} of ${lines.length.toLocaleString()} counted.`
    this.finishedOfflineTarget.hidden = false
    if (this.hasWorkspaceTarget) this.workspaceTarget.hidden = true
    this.element.querySelectorAll("form[data-count-done]").forEach(form => { form.hidden = true })
    this.finishedOfflineTarget.querySelector("[data-role='title']")?.focus()
  }

  hideFinishedOffline() {
    this.finishedShown = false
    if (this.hasFinishedOfflineTarget) { this.finishedOfflineTarget.hidden = true; this.finishedOfflineTarget.replaceChildren() }
    if (this.hasWorkspaceTarget) this.workspaceTarget.hidden = false
    this.element.querySelectorAll("form[data-count-done]").forEach(form => { form.hidden = false })
  }

  // ---- lots -----------------------------------------------------------------

  // A scanned lot-tracked item with no single line here (Counts::LotNeeded).
  askLot(data, op) {
    this.lotRequest = { item_id: data.item.id, location_id: data.location.id, code: op.body.code, symbology: op.body.symbology, source: op.body.source || "scan" }
    this.openLot({ title: `Which lot of ${data.item.name}?`, place: data.location.name, item: data.item.name, quantity: op.body.quantity || "1", lots: data.lots || [] })
  }

  // "Another lot here" on a line: a lot that isn't on the list at this place.
  anotherLot(event) {
    const { itemId, itemName, locationId, locationName } = event.currentTarget.dataset
    this.lotRequest = { item_id: itemId, location_id: locationId, source: "manual" }
    this.openLot({ title: `Another lot of ${itemName}`, place: locationName, item: itemName, quantity: "", lots: [] })
  }

  openLot({ title, place, item, quantity, lots }) {
    if (!this.hasLotDialogTarget) { this.say(title, false); return }
    const dialog = this.lotDialogTarget
    const form = dialog.querySelector("form")
    // The camera stops while the lot is chosen.
    this.closeHeads()
    this.lotItemName = item
    dialog.querySelector("[data-role='lot-title']").textContent = title
    dialog.querySelector("[data-role='lot-place']").textContent = `At ${place}`
    const choices = dialog.querySelector("[data-role='lot-choices']")
    choices.replaceChildren(...lots.map(lot => {
      const button = document.createElement("button")
      button.type = "button"
      button.className = "btn-secondary btn-sm"
      button.textContent = lot.label
      button.dataset.number = lot.number
      button.dataset.action = "count-session#pickLot"
      return button
    }))
    dialog.querySelector("[data-role='lot-choices-wrap']").hidden = lots.length === 0
    form.reset()
    form.elements.quantity.value = quantity
    this.lotError(null)
    dialog.showModal()
    const first = lots.length ? choices.querySelector("button") : form.elements.lot_number
    first?.focus()
  }

  pickLot(event) {
    const form = this.lotDialogTarget.querySelector("form")
    form.elements.lot_number.value = event.currentTarget.dataset.number
    form.elements.quantity.focus()
    form.elements.quantity.select()
  }

  countLot(event) {
    event.preventDefault()
    const form = event.target
    const number = form.elements.lot_number.value.trim()
    const quantity = form.elements.quantity.value.trim().replace(/,/g, "")
    if (!number) { this.lotError("Enter the lot number, or choose a lot above."); form.elements.lot_number.focus(); return }
    if (!/^\d+(\.\d+)?$/.test(quantity) || Number(quantity) === 0) { this.lotError("Enter how many you counted, like 12 or 2.5."); form.elements.quantity.focus(); return }
    const body = { ...this.lotRequest, lot_number: number, quantity, mode: "add" }
    if (form.elements.lot_expires_on.value) body.lot_expires_on = form.elements.lot_expires_on.value
    this.lotDialogTarget.close()
    this.enqueue(body, { label: `${this.lotItemName} · lot ${number}` })
  }

  closeLot() {
    this.lotDialogTarget.close()
    this.lotCancelled()
  }

  // Closed without counting (also Escape). A scan's entry was taken off the device, so say so.
  lotCancelled() {
    if (this.lotRequest?.source !== "manual") this.say("That scan wasn't counted: no lot was chosen.", false)
  }

  lotBackdrop(event) { if (event.target === this.lotDialogTarget) this.closeLot() }

  lotError(message) {
    const el = this.lotDialogTarget.querySelector("[data-role='lot-error']")
    el.textContent = message || ""
    el.hidden = !message
  }

  // Shows the new line by refreshing the list in place, then says what was counted
  // (in the message line as it is after the refresh).
  showNewLine(message) {
    scanFeedback(true)
    document.addEventListener("turbo:load", () => {
      const last = document.querySelector("[data-count-session-target='last']")
      if (last) { last.textContent = message; last.classList.remove("text-danger") }
    }, { once: true })
    visitFromScript(window.location.href)
  }

  // The "New codes found" panel, so a code can be named while counting.
  // Debounced: rapid scans refresh it once, after the last result.
  reloadFoundCodes() {
    clearTimeout(this.foundCodesTimer)
    this.foundCodesTimer = setTimeout(() => {
      const frame = document.getElementById("found-codes")
      if (!frame) return
      if (frame.src) frame.reload()
      else frame.src = frame.dataset.url
    }, 300)
  }

  async refreshSyncState() {
    const all = await this.outbox.all()
    const pending = all.filter(op => op.countId === this.countIdValue && op.status === "pending")
    // Refused entries from any count: they're this person's, on this device, and a count screen is
    // the only place they can be seen. They stay until the person clears them (clearRefused).
    this.refused = all.filter(op => op.status === "conflict")
    // Items, not taps: ten taps of +1 on one shelf are one item waiting.
    const items = new Set(pending.filter(op => op.kind !== "submit").map(op => op.body?.line_id ? `line:${op.body.line_id}` : op.body?.code ? `code:${op.body.code}` : op.id)).size
    if (this.refused.length) this.setSync("conflict", this.refused.length)
    else if (pending.length) this.setSync(navigator.onLine && !this.networkFailed ? "saving" : "offline", items)
    else this.setSync("saved")
    this.renderRefused()
  }

  setSync(state, n = 0) {
    if (!this.hasSyncTarget) return
    // Unchanged: leave it be, so the "See why" button keeps focus through the regular refresh.
    if (this.syncShown === `${state}:${n}`) return
    this.syncShown = `${state}:${n}`
    const labels = {
      saved: ["bg-success", "Saved"],
      saving: ["bg-accent animate-pulse", n > 1 ? `Saving ${n} items…` : "Saving…"],
      offline: ["bg-warning", n ? `${n.toLocaleString()} ${n === 1 ? "item" : "items"} waiting to send` : "Waiting to send"],
      conflict: ["bg-danger", `${n} couldn't be saved`]
    }
    const [dot, text] = labels[state]
    this.syncTarget.dataset.state = state
    this.syncLabel = [dot, text]
    this.mirrorSync()
    this.syncTarget.innerHTML = ""
    const dotEl = document.createElement("span"); dotEl.className = `size-2 rounded-full shrink-0 ${dot}`
    const textEl = document.createElement("span"); textEl.textContent = text
    this.syncTarget.append(dotEl, textEl)
    if (state === "conflict" && this.hasRefusedTarget) {
      const button = document.createElement("button")
      button.type = "button"
      button.className = "link"
      button.textContent = this.refusedTarget.hidden ? "See why" : "Hide"
      button.setAttribute("aria-expanded", String(!this.refusedTarget.hidden))
      button.setAttribute("aria-controls", this.refusedTarget.id)
      button.dataset.action = "count-session#toggleRefused"
      this.syncTarget.append(button)
    }
  }

  // The same status in the tally, so it's in view while counting one at a time.
  mirrorSync() {
    const slot = this.tallyItem?.querySelector("[data-role='sync']")
    if (!slot || !this.syncLabel) return
    const [dot, text] = this.syncLabel
    const dotEl = document.createElement("span"); dotEl.className = `size-2 rounded-full shrink-0 ${dot}`
    const textEl = document.createElement("span"); textEl.textContent = text
    slot.replaceChildren(dotEl, textEl)
  }

  // ---- entries that couldn't be saved -----------------------------------------

  toggleRefused(event) {
    const open = this.refusedTarget.hidden
    this.refusedTarget.hidden = !open
    event.currentTarget.textContent = open ? "Hide" : "See why"
    event.currentTarget.setAttribute("aria-expanded", String(open))
  }

  // Each refused entry: what was counted, when, on which count if not this one, and why it was refused.
  renderRefused() {
    if (!this.hasRefusedTarget) return
    const panel = this.refusedTarget
    const refused = this.refused || []
    if (!refused.length) { panel.hidden = true; panel.replaceChildren(); return }
    const el = (tag, className, text) => { const e = document.createElement(tag); e.className = className; if (text != null) e.textContent = text; return e }
    const list = el("ul", "space-y-2")
    for (const op of refused) {
      const item = el("li", "")
      const where = op.countId === this.countIdValue ? null : (op.countName || "Another count")
      item.append(el("span", "block font-medium", [this.describeEntry(op), this.when(op), where].filter(Boolean).join(" · ")),
                  el("span", "block text-muted", op.lastError || "Refused"))
      list.append(item)
    }
    const clear = el("button", "btn-outline btn-sm", "Clear these")
    clear.type = "button"
    clear.dataset.action = "count-session#clearRefused"
    panel.replaceChildren(
      el("p", "font-semibold", refused.length === 1 ? "This entry couldn't be saved" : `These ${refused.length} entries couldn't be saved`),
      list,
      el("p", "text-muted", refused.length === 1
        ? "It wasn't counted and won't be sent again. Note it if it needs counting again, then clear it from this device."
        : "They weren't counted and won't be sent again. Note anything that needs counting again, then clear them from this device."),
      clear
    )
    if (!this.hasSyncTarget) panel.hidden = false // no status line to open it from (the review page)
  }

  async clearRefused() {
    for (const op of this.refused || []) await this.outbox.remove(op.id)
    this.refusedTarget.hidden = true
    await this.refreshSyncState()
    this.say("Cleared the entries that couldn't be saved.", true)
  }

  describeEntry(op) {
    if (op.kind === "submit") return "Finishing counting"
    const { quantity, mode, code } = op.body || {}
    const name = op.label || code || "An entry"
    if (mode === "set") return `${name}: ${quantity}`
    return `${name}: ${parseFloat(quantity) < 0 ? "" : "+"}${quantity}`
  }

  when(op) {
    const at = new Date(op.body?.recorded_at || op.createdAt)
    if (Number.isNaN(at.getTime())) return null
    return shortTime(at)
  }

  // The item a line is for, from the snapshot or the row on screen.
  lineName(lineId, row) {
    const line = lineId && (this.lines || []).find(l => String(l.id) === String(lineId))
    return line?.item_name || row?.querySelector("p.font-medium")?.textContent.trim() || null
  }

  // ---- DOM ------------------------------------------------------------------

  // Keeps the progress card right even when live updates were missed (offline, reconnecting).
  updateProgress({ counted, total, percent }) {
    const card = document.getElementById(`progress_stock_count_${this.countIdValue}`)
    if (!card) return
    card.dataset.counted = counted
    card.dataset.total = total
    this.syncCounts(Number(counted), Number(total))
    const set = (key, text) => { const el = card.querySelector(`[data-progress="${key}"]`); if (el) el.textContent = text }
    set("counted", counted)
    set("of", `of ${total} counted`)
    set("percent", `${percent}%`)
    const bar = card.querySelector("[role=progressbar] > div")
    if (bar) bar.style.width = `${percent}%`
    card.querySelector("[role=progressbar]")?.setAttribute("aria-valuenow", counted)
  }

  // The "To count" and "Counted" tabs, and what "Done counting" will warn about.
  syncCounts(counted, total) {
    if (!Number.isFinite(counted) || !Number.isFinite(total)) return
    const remaining = Math.max(total - counted, 0)
    const bar = this.tallyItem?.querySelector("[data-role='progress-bar']")
    if (bar) bar.style.width = `${total ? Math.round((counted / total) * 100) : 0}%`
    const n = (x) => x.toLocaleString()
    this.element.querySelectorAll("[data-count-tab='todo']").forEach(a => { a.textContent = `To count (${n(remaining)})` })
    this.element.querySelectorAll("[data-count-tab='counted']").forEach(a => { a.textContent = `Counted (${n(counted)})` })
    this.element.querySelectorAll("form[data-count-done]").forEach(form => {
      form.dataset.turboConfirm = remaining > 0
        ? form.dataset.confirmSome.replace("%{n}", n(remaining)).replace("%{total}", n(total))
        : form.dataset.confirmAll
      // A quiet button until everything is counted; then it's the next thing to press (ADR-060).
      const button = form.querySelector("button")
      if (button && form.dataset.countDoneQuiet !== undefined) {
        button.classList.toggle("btn-primary", remaining === 0)
        button.classList.toggle("btn-secondary", remaining > 0)
      }
    })
  }

  findRow(lineId) { return this.rowTargets.find(r => r.dataset.lineId === String(lineId)) }

  updateRow(line) {
    const row = this.findRow(line.id)
    if (!row) return
    const input = row.querySelector("[data-count-session-target='input']")
    if (input && document.activeElement !== input) {
      input.value = line.counted_quantity === null ? "" : this.format(parseFloat(line.counted_quantity))
      input.dataset.committed = input.value
    }
    row.dataset.status = line.status
    this.markRow(row, line.status === "counted" ? "counted" : "")
  }

  markRow(row, state) {
    const slot = row.querySelector("[data-role='state']")
    if (!slot) return
    slot.innerHTML = state === "saving"
      ? '<span class="size-2.5 rounded-full bg-accent animate-pulse" title="Saving"></span>'
      : state === "counted" ? '<span class="text-success" title="Counted"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="size-5" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="m8.5 12 2.5 2.5 4.5-5"/></svg></span>' : ""
  }

  say(message, ok) {
    const shown = this.mode === "tally" && this.tallyItem?.querySelector("[data-role='message']")
    if (shown) { shown.textContent = message; shown.classList.remove("text-warning"); shown.classList.toggle("text-danger", !ok); shown.classList.toggle("text-muted", ok) }
    if (!this.hasLastTarget) return
    this.lastTarget.textContent = message
    this.lastTarget.classList.remove("text-warning")
    this.lastTarget.classList.toggle("text-danger", !ok)
    this.lastTarget.classList.toggle("text-muted", ok)
  }

  // A question, not an error: in the warning colour. The status line reads it out on the list; one at a time hides
  // that line, so it's read out from here.
  warn(message) {
    const places = [this.mode === "tally" && this.tallyItem?.querySelector("[data-role='message']"), this.hasLastTarget && this.lastTarget]
    for (const place of places.filter(Boolean)) {
      place.textContent = message
      place.classList.remove("text-danger", "text-muted")
      place.classList.add("text-warning")
    }
    if (this.mode === "tally") announce(message)
  }

  // The next number typed answers it: back to the instructions.
  unwarn() {
    const tally = this.mode === "tally" && this.tallyItem?.querySelector("[data-role='message'].text-warning")
    if (tally) { tally.textContent = ""; tally.classList.remove("text-warning") }
    if (!this.hasLastTarget || !this.lastTarget.classList.contains("text-warning")) return
    this.lastTarget.classList.remove("text-warning")
    this.lastTarget.textContent = this.lastTarget.dataset[this.mode === "tally" ? "tallyText" : "listText"] || ""
  }

  format(n) { return Number.isInteger(n) ? String(n) : String(Math.round(n * 10000) / 10000) }
}
