import { Controller } from "@hotwired/stimulus"
import { postJSON, uuid } from "lib/http"
import { scanFeedback, scanStatus } from "lib/feedback"
import { Outbox } from "lib/outbox"
import { KV } from "lib/kv"
import { lookupCandidates, indexLines } from "lib/barcode_lookup"
import { visitFromScript } from "lib/native_in_place"
import { PER_PAGE, currentLines, linesFor, lineRow, emptyState, el, packMultiplier } from "lib/offline_count"
import { warmScanner } from "lib/pwa"

// The counting screen. Every action (scan, typed quantity, +/-) becomes an
// entry with a client UUID, is written to the device outbox first, then sent.
// If the network drops, entries wait on the device and sync automatically;
// the server applies each UUID once, so retries never double count.
//
// Offline, the list is drawn on the device instead (renderOffline): any tab,
// place, search or page of the count, from its lines kept here (the snapshot)
// with what's still waiting to be sent on top. The snapshot follows what's
// counted, here and by others, so it's up to date when the connection goes.
export default class extends Controller {
  static targets = ["row", "input", "location", "scanQuantity", "last", "sync", "list", "progress", "refused", "lotDialog", "lines", "icons"]
  static values = { entriesUrl: String, snapshotUrl: String, countId: Number, countName: String, locationId: Number, org: String, user: Number }

  connect() {
    this.outbox = new Outbox(`${this.userValue}:${this.orgValue}`)
    this.kv = new KV(`${this.userValue}:${this.orgValue}`)
    this.loadSnapshot()
    this.flush()
    this.timer = setInterval(() => this.flush(), 15000)
    // The camera's barcode reader, kept on the device in case it's needed offline (the native apps scan natively).
    if (this.hasIconsTarget && !document.body.classList.contains("native")) warmScanner()
  }

  disconnect() {
    clearInterval(this.timer); clearTimeout(this.retryTimer); clearTimeout(this.foundCodesTimer); clearTimeout(this.commitTimer)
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
    if (!navigator.onLine || !this.snapshotUrlValue) return
    try {
      const response = await fetch(this.snapshotUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return
      const snapshot = await response.json()
      await this.kv.set(this.snapshotKey, snapshot)
      this.useSnapshot(snapshot)
      this.reached()
      if (!cached && this.offlineView()) this.renderOffline()
    } catch {
      // The device is online but the server can't be reached: carry on from the device.
      this.networkFailed = true
      this.renderOffline()
    }
  }

  useSnapshot(snapshot) {
    this.snapshot = snapshot
    this.lines = snapshot.lines || []
    this.index = indexLines(this.lines)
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
    const { code, symbology, mode } = event.detail || {}
    if (mode !== "count" || !code) return
    const quantity = this.hasScanQuantityTarget ? (this.scanQuantityTarget.value || "1") : "1"
    const locationId = this.currentLocationId()
    if (!locationId) {
      this.say("Choose where you're counting first (Counting at…), or scan a location label.", false)
      return
    }
    const line = this.localLine(code, locationId)
    if (line) {
      // Known on this device: count it immediately and send the exact line.
      // A pack's barcode counts the whole pack; the server works it out the same way.
      const row = this.findRow(line.id)
      if (row) {
        const input = row.querySelector("[data-count-session-target='input']")
        input.value = this.format((parseFloat(input.value) || 0) + (parseFloat(quantity) || 1) * packMultiplier(code, line))
      }
      if (!navigator.onLine || this.networkFailed) { scanFeedback(true, row); this.say(`${line.item_name}: counted on this device`, true) }
      this.enqueue({ line_id: line.id, code, symbology, quantity, mode: "add", source: "scan" }, { row, label: line.item_name })
    } else {
      if (!navigator.onLine || this.networkFailed) this.say(`${code} saved — it will be matched when you're back online`, true)
      this.enqueue({ code, symbology, quantity, mode: "add", location_id: locationId, source: "scan" }, { label: code })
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
    input.dataset.committed = value
    this.enqueue({ line_id: row.dataset.lineId, quantity: value, mode: "set", source: "manual" }, { row })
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
      await this.flush()
      const waiting = (await this.outbox.pending()).filter(op => op.countId === this.countIdValue)
      if (waiting.length) {
        this.say(`${waiting.length === 1 ? "1 count hasn't" : `${waiting.length} counts haven't`} been sent yet. Get back online, then press Done counting again.`, false)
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

  changeLocation() {
    const id = this.locationTarget.value
    const url = new URL(window.location.href)
    if (id) url.searchParams.set("location_id", id); else url.searchParams.delete("location_id")
    url.searchParams.delete("page")
    window.Turbo.visit(url.toString(), { action: "replace" })
  }

  currentLocationId() {
    return (this.hasLocationTarget && this.locationTarget.value) || (this.locationIdValue || null)
  }

  // ---- sync -----------------------------------------------------------------

  async enqueue(body, { row = null, label = null } = {}) {
    const op = {
      id: uuid(), url: this.entriesUrlValue, countId: this.countIdValue, countName: this.countNameValue,
      label: label || this.lineName(body.line_id, row), // to say what it was if it's refused
      body: { ...body, client_uuid: null, recorded_at: new Date().toISOString() }
    }
    op.body.client_uuid = op.id
    await this.outbox.put(op)
    window.MagpieNative?.enqueue?.({
      id: op.id, type: "count_entry.create", recorded_at: op.body.recorded_at,
      payload: { count_id: this.countIdValue, line_id: body.line_id, location_id: body.location_id, code: body.code, quantity: body.quantity, mode: body.mode, packs: body.packs }
    })
    if (row) this.markRow(row, "saving")
    this.setSync("saving")
    this.flush()
  }

  async flush() {
    if (!navigator.onLine) { this.refreshSyncState(); return }
    await this.outbox.flush(
      // Entries that sat in the outbox use their device timestamp (skew-corrected on the server).
      (op) => postJSON(op.url, { ...op.body, sent_at: new Date().toISOString(), source: (op.attempts > 0 || Date.now() - op.createdAt > 3000) ? "offline" : op.body.source }),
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
    if (state === "waiting") this.networkFailed = true
    if (state === "synced" || state === "conflict") { this.networkFailed = false; this.reached() }
    if (op.countId !== this.countIdValue) return
    if (state === "synced" && data) {
      if (data.line) this.rememberLine(data.line)
      if (data.progress) this.updateProgress(data.progress)
      if (data.status === "ok" && data.line && op.body.lot_number && !this.findRow(data.line.id)) {
        // A lot new to this place: its line isn't on the page yet.
        this.showNewLine(`${data.line.item_name} · lot ${op.body.lot_number} · ${data.line.location_name}: ${data.line.display}`)
      } else if (data.status === "ok" && data.line) {
        this.updateRow(data.line)
        if (op.body.source === "scan" || op.body.lot_number) {
          scanFeedback(true, this.findRow(data.line.id))
          this.say(`${data.line.item_name} · ${data.line.location_name}: ${data.line.display}${data.packs ? ` (+${data.packs})` : ""}${data.line.added ? " (new here)" : ""}`, true)
        }
      } else if (data.status === "unknown") {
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
  reached() {
    if (!document.body.hasAttribute("data-offline-copy")) return
    document.body.removeAttribute("data-offline-copy")
    window.dispatchEvent(new CustomEvent("app:connection-changed"))
  }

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
    const params = new URL(window.location.href).searchParams
    const filter = params.get("filter") || ""
    const q = (params.get("q") || "").trim()
    const locationId = params.get("location_id") || ""
    const pending = (await this.outbox.pending()).filter(op => op.countId === this.countIdValue)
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
    if (this.offlineLines.length === 0) {
      this.linesTarget.replaceChildren(
        filter === "todo" && !q ? emptyState("Everything here is counted", "Check the list, then press Done counting.")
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
    if (hidden) hidden.value = locationId
    if (this.hasLocationTarget && this.locationTarget.tagName === "SELECT") this.locationTarget.value = locationId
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
    // One sheet at a time: the camera stops while the lot is chosen.
    const scanner = document.querySelector("[data-scanner-target='dialog'][open]")
    if (scanner) scanner.close()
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
    if (this.refused.length) this.setSync("conflict", this.refused.length)
    else if (pending.length) this.setSync(navigator.onLine && !this.networkFailed ? "saving" : "offline", pending.length)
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
      saving: ["bg-accent animate-pulse", n ? `Saving ${n}…` : "Saving…"],
      offline: ["bg-warning", `${n} saved offline — will sync`],
      conflict: ["bg-danger", `${n} couldn't be saved`]
    }
    const [dot, text] = labels[state]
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
    const { quantity, mode, code } = op.body || {}
    const name = op.label || code || "An entry"
    if (mode === "set") return `${name}: ${quantity}`
    return `${name}: ${parseFloat(quantity) < 0 ? "" : "+"}${quantity}`
  }

  when(op) {
    const at = new Date(op.body?.recorded_at || op.createdAt)
    if (Number.isNaN(at.getTime())) return null
    const sameDay = at.toDateString() === new Date().toDateString()
    return sameDay ? at.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" })
                   : at.toLocaleString([], { month: "short", day: "numeric", hour: "numeric", minute: "2-digit" })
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
    const n = (x) => x.toLocaleString()
    this.element.querySelectorAll("[data-count-tab='todo']").forEach(a => { a.textContent = `To count (${n(remaining)})` })
    this.element.querySelectorAll("[data-count-tab='counted']").forEach(a => { a.textContent = `Counted (${n(counted)})` })
    this.element.querySelectorAll("form[data-count-done]").forEach(form => {
      form.dataset.turboConfirm = remaining > 0
        ? form.dataset.confirmSome.replace("%{n}", n(remaining)).replace("%{total}", n(total))
        : form.dataset.confirmAll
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
    scanStatus(message, ok)
    if (!this.hasLastTarget) return
    this.lastTarget.textContent = message
    this.lastTarget.classList.toggle("text-danger", !ok)
    this.lastTarget.classList.toggle("text-muted", ok)
  }

  format(n) { return Number.isInteger(n) ? String(n) : String(Math.round(n * 10000) / 10000) }
}
