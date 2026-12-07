import { Controller } from "@hotwired/stimulus"
import { clearDeviceData } from "lib/pwa"

// How long signing out waits to count what's still waiting to be sent, and to clear the device, before going on.
const PATIENCE = 2000
const within = (promise, otherwise) => Promise.race([promise, new Promise(resolve => setTimeout(() => resolve(otherwise), PATIENCE))])

// Signing out wipes device-local offline data and the native queue/token so
// the next person on this device can't see or send it. If work is still
// waiting to sync, the person is warned first — nothing disappears silently.
// It always goes ahead: a device that can't say what's waiting asks anyway,
// and clearing that takes too long carries on as the page leaves.
export default class extends Controller {
  async clear(event) {
    if (this.confirmed) return
    event.preventDefault()
    if (this.busy) return
    this.busy = true
    try {
      const pending = await within(this.pendingCount(), null)
      const question = pending === null
        ? "Magpie couldn't check this device for changes that haven't been sent yet. Sign out anyway? Anything not sent is discarded."
        : pending > 0
          ? `${pending} ${pending === 1 ? "change made on this device hasn't" : "changes made on this device haven't"} been sent yet. Sign out and discard ${pending === 1 ? "it" : "them"}?`
          : null
      if (question && !window.confirm(question)) return
      try { window.MagpieNative?.clearOffline?.() } catch {}
      await within(clearDeviceData())
      this.confirmed = true
      this.element.requestSubmit()
    } finally {
      this.busy = false
    }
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
