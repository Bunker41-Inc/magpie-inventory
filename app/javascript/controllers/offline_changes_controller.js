import { Controller } from "@hotwired/stimulus"
import { changesOutbox, sendChanges } from "lib/offline_changes"
import { serverReached } from "lib/pwa"

// Sends the stock changes made with no connection (ADR-049) whenever there's one: when a page opens, when the
// device comes back online, right after a change is queued, and every 15 seconds while some wait. Shows how many
// wait, or couldn't be applied, with a link to "Waiting to send". In every organization page's layout.
const EVERY = 15000

export default class extends Controller {
  static targets = ["status", "text"]
  static values = { user: String, org: String, url: String }

  connect() {
    this.outbox = changesOutbox(this.userValue, this.orgValue)
    this.send = () => this.flush()
    window.addEventListener("online", this.send)
    window.addEventListener("offline:change-queued", this.send)
    window.addEventListener("offline:changes-updated", this.send)
    this.timer = setInterval(() => this.flush(), EVERY)
    this.flush()
  }

  disconnect() {
    window.removeEventListener("online", this.send)
    window.removeEventListener("offline:change-queued", this.send)
    window.removeEventListener("offline:changes-updated", this.send)
    clearInterval(this.timer)
  }

  async flush() {
    if (navigator.onLine && !this.flushing) {
      this.flushing = true
      try {
        const { sent } = await sendChanges(this.outbox, this.urlValue)
        if (sent) {
          serverReached()
          window.dispatchEvent(new CustomEvent("offline:sync")) // what the server now has, for what the device shows
          window.dispatchEvent(new CustomEvent("offline:changes-sent"))
        }
      } catch {} finally { this.flushing = false }
    }
    this.show()
  }

  async show() {
    if (!this.hasStatusTarget) return
    const all = await this.outbox.all()
    const pending = all.filter(op => op.status === "pending").length
    const refused = all.filter(op => op.status === "conflict").length
    const parts = []
    if (pending) parts.push(pending === 1 ? "1 change waiting to send" : `${pending} changes waiting to send`)
    if (refused) parts.push(refused === 1 ? "1 couldn't be applied" : `${refused} couldn't be applied`)
    this.textTarget.textContent = parts.join(" · ")
    this.statusTarget.hidden = parts.length === 0
    this.statusTarget.classList.toggle("text-danger", refused > 0)
  }
}
