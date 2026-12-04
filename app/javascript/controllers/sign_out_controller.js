import { Controller } from "@hotwired/stimulus"
import { clearDeviceData } from "lib/pwa"

// Signing out wipes device-local offline data and the native queue/token so
// the next person on this device can't see or send it. If work is still
// waiting to sync, the person is warned first — nothing disappears silently.
export default class extends Controller {
  async clear(event) {
    if (this.confirmed) return
    event.preventDefault()
    const pending = await this.pendingCount()
    if (pending > 0 && !window.confirm(`${pending} ${pending === 1 ? "change made on this device hasn't" : "changes made on this device haven't"} been sent yet. Sign out and discard ${pending === 1 ? "it" : "them"}?`)) return
    try { window.MagpieNative?.clearOffline?.() } catch {}
    await clearDeviceData()
    this.confirmed = true
    this.element.requestSubmit()
  }

  async pendingCount() {
    if (!indexedDB.databases) return 0
    try {
      const { Outbox } = await import("lib/outbox")
      const dbs = (await indexedDB.databases()).filter(d => d.name?.startsWith("magpie-outbox:"))
      let total = 0
      for (const db of dbs) total += (await new Outbox(db.name.replace("magpie-outbox:", "")).pending()).length
      return total
    } catch { return 0 }
  }
}
