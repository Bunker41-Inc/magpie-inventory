import { Controller } from "@hotwired/stimulus"
import { postJSON } from "lib/http"
import { scanFeedback, scanStatus } from "lib/feedback"
import { queueChange, changesOutbox } from "lib/offline_changes"
import { OfflineStore } from "lib/offline_store"
import { itemForCode } from "lib/offline_stock"
import { KV } from "lib/kv"

// Scan-to-pick. Picks are recorded on the server as they happen (no stock
// change until the list is completed); over-picking is rejected. Scanning a
// serial number picks that unit; lot-tracked lines can switch lot. Lines with
// lots or serial numbers come back re-rendered after each pick.
//
// With no connection (ADR-051) a pick, or a lot chosen, is queued on the device
// and shown here straight away; a scan finds its line from the items the device
// keeps. What the server last said was picked is kept on the device too, so the
// list opens offline as it was left. Serial numbers need a connection.
export default class extends Controller {
  static targets = ["row", "input", "progress", "message"]
  static values = { url: String, list: Number, reference: String, user: String, org: String }

  connect() {
    if (!this.userValue) return
    this.kv = new KV(`${this.userValue}:${this.orgValue}`)
    if (this.offline()) this.restore()
  }

  offline() { return !navigator.onLine || document.body.hasAttribute("data-offline-copy") }

  // Opened offline: the picks the server last confirmed, then those still waiting on this device.
  async restore() {
    const known = (await this.kv.get(`pick:${this.listValue}`)) || {}
    for (const [lineId, picked] of Object.entries(known)) this.showPicked(this.row(lineId), Number(picked))
    const waiting = (await changesOutbox(this.userValue, this.orgValue).pending()).filter(op => op.type === "pick.record" && op.payload.pick_list_id === this.listValue)
    for (const op of waiting) this.applyPick(this.row(op.payload.line_id), op.payload)
    this.updateProgress()
  }

  row(lineId) { return this.rowTargets.find(r => r.dataset.lineId === String(lineId)) }

  async scanned(event) {
    const { code, mode } = event.detail || {}
    if (mode !== "pick" || !code) return
    if (!this.offline()) return this.send({ code, quantity: "1", mode: "add" })
    // Offline: the item the code is, from what the device keeps, and the first line of it not picked in full.
    const data = await new OfflineStore({ user: this.userValue, org: this.orgValue }).all()
    const item = data && itemForCode(data, code)
    const rows = item ? this.rowTargets.filter(r => r.dataset.itemId === String(item.id)) : []
    const row = rows.find(r => !this.isDone(r)) || rows[0]
    if (!row) { this.say(`${code} isn't on this pick list, as far as this device knows.`, false); scanFeedback(false); return }
    await this.queue({ line_id: row.dataset.lineId, quantity: "1", mode: "add" }, row)
    this.dispatch("sent", { prefix: "walk", detail: { lineId: row.dataset.lineId, own: false } })
  }

  // One line at a time (walk_controller): each press of the clicker is a pick, added (or, typed, set) like a scan.
  walked(event) {
    const row = event.target.closest("[data-line-id]")
    const { value, delta, mode } = event.detail
    this.send({ line_id: row.dataset.lineId, quantity: String(mode === "set" ? value : delta), mode }, row, { own: true })
  }

  set(event) {
    const row = event.target.closest("[data-line-id]")
    this.send({ line_id: row.dataset.lineId, quantity: event.target.value || "0", mode: "set" }, row)
  }

  setAndNext(event) {
    event.preventDefault()
    this.set(event)
    const next = this.inputTargets[this.inputTargets.indexOf(event.target) + 1]
    if (next) { next.focus(); next.select() }
  }

  all(event) {
    const row = event.target.closest("[data-line-id]")
    const input = row.querySelector("input")
    const total = row.querySelector("[data-requested]")?.dataset.requested
    if (total) input.value = total
    this.send({ line_id: row.dataset.lineId, quantity: input.value, mode: "set" }, row)
  }

  chooseLot(event) {
    const row = event.target.closest("[data-line-id]")
    if (event.target.value) this.send({ line_id: row.dataset.lineId, lot_id: event.target.value }, row)
  }

  addUnit(event) {
    const row = event.target.closest("[data-line-id]")
    if (event.target.value) this.send({ line_id: row.dataset.lineId, unit_id: event.target.value, mode: "add" }, row)
  }

  removeUnit(event) {
    const row = event.target.closest("[data-line-id]")
    this.send({ line_id: row.dataset.lineId, unit_id: String(event.params.unitId), mode: "remove" }, row)
  }

  // Recorded, then told to one line at a time (walk_controller), which shows what was recorded and follows a scan.
  async send(body, row = null, { own = false } = {}) {
    const lineId = await this.record(body, row)
    this.dispatch("sent", { prefix: "walk", detail: { lineId: lineId ?? body.line_id, own } })
  }

  async record(body, row) {
    if (this.offline() && !body.code) return this.queue(body, row)
    let failed = false
    const { ok, data } = await postJSON(this.urlValue, body).catch(() => { failed = true; return { ok: false, data: { message: "You're offline — picks need a connection." } } })
    if (failed && !body.code) return this.queue(body, row)
    if (ok && data?.line) this.remember(data.line.id, data.line.picked)
    if (ok && data?.line) {
      let target = this.rowTargets.find(r => r.dataset.lineId === String(data.line.id))
      if (target && data.html) {
        target.outerHTML = data.html
        target = this.rowTargets.find(r => r.dataset.lineId === String(data.line.id))
      } else if (target) {
        const input = target.querySelector("input")
        if (input && document.activeElement !== input) input.value = data.line.picked
        // Fully picked lines turn green, as the server renders them.
        const done = data.line.done && Number(data.line.picked) > 0
        target.classList.toggle("bg-success-soft", done)
        const check = target.querySelector("[data-action~='pick-session#all']")
        check?.classList.toggle("btn-primary", done)
        check?.classList.toggle("btn-secondary", !done)
      }
      if (this.hasProgressTarget) this.progressTarget.textContent = data.progress
      const what = [data.line.item_name, data.line.serial, data.line.lot && `lot ${data.line.lot}`].filter(Boolean).join(" · ")
      this.say(`${what}: ${data.line.picked} of ${data.line.requested}${data.line.done ? " ✓" : ""}`, true)
      scanFeedback(true, target)
      return data.line.id
    } else {
      this.say(data?.message || "Couldn't record that pick.", false)
      scanFeedback(false, row)
      // Put a lot or serial number choice back the way it was.
      row?.querySelectorAll("select").forEach(select => { select.value = [...select.options].find(o => o.defaultSelected)?.value ?? "" })
    }
  }

  say(text, ok) {
    scanStatus(text, ok)
    if (!this.hasMessageTarget) return
    this.messageTarget.textContent = text
    this.messageTarget.classList.toggle("text-danger", !ok)
  }

  // ---- offline (ADR-051) ------------------------------------------------------

  async queue(body, row) {
    if (body.unit_id || row?.hasAttribute("data-serialized")) {
      this.say("Serial numbers need a connection: pick them when you're back online.", false)
      scanFeedback(false, row)
      row?.querySelectorAll("select").forEach(select => { select.value = [...select.options].find(o => o.defaultSelected)?.value ?? "" })
      return
    }
    const name = row?.dataset.itemName || "item"
    const label = body.lot_id ? `chose a lot of ${name} on ${this.referenceValue}` : `picked ${body.mode === "set" ? "" : "+"}${body.quantity} of ${name} on ${this.referenceValue}`
    await queueChange({ user: this.userValue, org: this.orgValue, type: "pick.record", label,
                        payload: { pick_list_id: this.listValue, line_id: Number(body.line_id), quantity: body.quantity, mode: body.mode, lot_id: body.lot_id ? Number(body.lot_id) : null } })
    if (!body.lot_id) this.applyPick(row, body)
    this.updateProgress()
    const requested = row?.querySelector("[data-requested]")?.dataset.requested
    this.say(`Saved on this device: ${name}${body.lot_id ? ", lot chosen" : `: ${this.picked(row)} of ${requested ?? "?"}`}. It's sent when you're back online.`, true)
    scanFeedback(true, row)
  }

  applyPick(row, { quantity, mode }) {
    if (!row || quantity === undefined || quantity === null) return
    const now = mode === "set" ? Number(quantity) : this.picked(row) + Number(quantity)
    this.showPicked(row, Math.max(0, now))
  }

  picked(row) { return Number(row?.querySelector("input[data-pick-session-target='input']")?.value || 0) }

  isDone(row) {
    const requested = Number(row.querySelector("[data-requested]")?.dataset.requested)
    return Number.isFinite(requested) && this.picked(row) >= requested
  }

  showPicked(row, picked) {
    const input = row?.querySelector("input[data-pick-session-target='input']")
    if (!input) return
    if (document.activeElement !== input) input.value = String(Math.round(picked * 10000) / 10000)
    const done = this.isDone(row) && picked > 0
    row.classList.toggle("bg-success-soft", done)
    const check = row.querySelector("[data-action~='pick-session#all']")
    check?.classList.toggle("btn-primary", done)
    check?.classList.toggle("btn-secondary", !done)
  }

  // PickList#progress_percent: the average share of each line picked.
  updateProgress() {
    if (!this.hasProgressTarget || !this.rowTargets.length) return
    const shares = this.rowTargets.map(row => {
      const requested = Number(row.querySelector("[data-requested]")?.dataset.requested)
      return requested > 0 ? Math.min(this.picked(row) / requested, 1) : 0
    })
    this.progressTarget.textContent = String(Math.round(shares.reduce((a, b) => a + b, 0) * 100 / shares.length))
  }

  // What the server says is picked, kept for opening this list offline.
  async remember(lineId, picked) {
    if (!this.kv) return
    const key = `pick:${this.listValue}`
    const known = (await this.kv.get(key)) || {}
    known[lineId] = picked
    await this.kv.set(key, known)
  }
}
