import { Controller } from "@hotwired/stimulus"
import { postJSON } from "lib/http"
import { scanFeedback, scanStatus } from "lib/feedback"

// Scan-to-pick. Picks are recorded on the server as they happen (no stock
// change until the list is completed); over-picking is rejected. Scanning a
// serial number picks that unit; lot-tracked lines can switch lot. Lines with
// lots or serial numbers come back re-rendered after each pick.
export default class extends Controller {
  static targets = ["row", "input", "progress", "message"]
  static values = { url: String }

  scanned(event) {
    const { code, mode } = event.detail || {}
    if (mode !== "pick" || !code) return
    this.send({ code, quantity: "1", mode: "add" })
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

  async send(body, row = null) {
    const { ok, data } = await postJSON(this.urlValue, body).catch(() => ({ ok: false, data: { message: "You're offline — picks need a connection." } }))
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
}
