import { Controller } from "@hotwired/stimulus"
import { changesOutbox } from "lib/offline_changes"

// Undo in a toast (ADR-076): after Use, Waste, Move, Update stock, Use kit or Check out, for 30 seconds, to the person
// who made the change (the server checks all of that again). Undoing needs the server, so with no connection the
// button gives way to a note. So it does while a change to the same item is still waiting to send from this device
// (lib/offline_changes.js, only read here): it would reach the server after the undo, and only "Waiting to send" can
// take it back.
export default class extends Controller {
  static targets = ["form", "note"]
  static values = { seconds: { type: Number, default: 30 }, user: String, org: String, items: Array, waitingUrl: String }

  connect() {
    this.timer = setTimeout(() => this.expire(), this.secondsValue * 1000)
    this.check = () => this.update()
    window.addEventListener("online", this.check)
    window.addEventListener("offline", this.check)
    window.addEventListener("offline:change-queued", this.check)
    window.addEventListener("offline:changes-sent", this.check)
    this.update()
  }

  disconnect() {
    clearTimeout(this.timer)
    window.removeEventListener("online", this.check)
    window.removeEventListener("offline", this.check)
    window.removeEventListener("offline:change-queued", this.check)
    window.removeEventListener("offline:changes-sent", this.check)
  }

  async update() {
    if (this.expired || !this.hasFormTarget) return
    const reason = !navigator.onLine ? "offline" : (await this.waiting()) ? "waiting" : null
    if (this.expired || !this.hasFormTarget) return
    this.formTarget.hidden = !!reason
    this.noteTarget.hidden = !reason
    this.noteTarget.replaceChildren()
    if (reason === "offline") this.noteTarget.textContent = "Undo needs a connection."
    if (reason === "waiting") {
      const link = document.createElement("a")
      link.href = this.waitingUrlValue
      link.className = "link"
      link.textContent = "Waiting to send"
      this.noteTarget.append("A change to this is still waiting to send from this device, so it can't be undone here. You can remove it under ", link, ".")
    }
  }

  // Changes kept on this device and not sent yet that touch the same items.
  async waiting() {
    if (!this.userValue || !this.orgValue || this.itemsValue.length === 0) return false
    try {
      const items = new Set(this.itemsValue.map(String))
      const pending = await changesOutbox(this.userValue, this.orgValue).pending()
      return pending.some(op => items.has(String(op.payload?.item_id)))
    } catch {
      return false
    }
  }

  submit(event) {
    if (navigator.onLine && !this.expired) return
    event.preventDefault()
    this.update()
  }

  // After 30 seconds Undo isn't offered; the toast fades on its own.
  expire() {
    this.expired = true
    if (this.hasFormTarget) this.formTarget.remove()
    this.noteTarget.hidden = true
  }
}
