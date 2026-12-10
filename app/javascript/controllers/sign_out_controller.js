import { Controller } from "@hotwired/stimulus"
import { clearDeviceData } from "lib/pwa"
import { announce } from "lib/accessibility"

// How long signing out waits to count what's still waiting to be sent, and to clear the device, before going on.
const PATIENCE = 2000
const within = (promise, otherwise) => Promise.race([promise, new Promise(resolve => setTimeout(() => resolve(otherwise), PATIENCE))])

// Signing out wipes device-local offline data and the native queue/token so
// the next person on this device can't see or send it. If work is still
// waiting to sync, the person is warned first — nothing disappears silently.
// It always goes ahead: a device that can't say what's waiting asks anyway,
// and clearing that takes too long carries on as the page leaves. All this can
// take a few seconds, so the button says "Signing out…" from the tap.
export default class extends Controller {
  static targets = ["label"]

  connect() {
    this.restore = this.restore.bind(this)
    this.ended = this.ended.bind(this)
    document.addEventListener("turbo:before-cache", this.restore)
    this.element.addEventListener("turbo:submit-end", this.ended)
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.restore)
    this.element.removeEventListener("turbo:submit-end", this.ended)
  }

  // The sign-out request itself failed (no connection): the button says Sign out again, and a new tap starts over.
  ended(event) {
    if (event.detail?.success) return
    this.confirmed = false
    this.restore()
  }

  async clear(event) {
    if (this.confirmed) return
    event.preventDefault()
    if (this.busy) return
    this.busy = true
    this.showBusy()
    try {
      const pending = await within(this.pendingCount(), null)
      const question = pending === null
        ? "Magpie couldn't check this device for changes that haven't been sent yet. Sign out anyway? Anything not sent is discarded."
        : pending > 0
          ? `${pending} ${pending === 1 ? "change made on this device hasn't" : "changes made on this device haven't"} been sent yet. Sign out and discard ${pending === 1 ? "it" : "them"}?`
          : null
      if (question && !window.confirm(question)) return this.restore()
      try { window.MagpieNative?.clearOffline?.() } catch {}
      await within(clearDeviceData())
      this.confirmed = true
      this.element.requestSubmit()
    } finally {
      this.busy = false
    }
  }

  // As data-turbo-submits-with does for other buttons, but from the tap: Turbo's starts only once the form is sent.
  showBusy() {
    const label = this.label
    if (!label || this.originalLabel !== undefined) return
    this.originalLabel = label.textContent
    label.textContent = "Signing out…"
    this.button?.setAttribute("aria-busy", "true")
    announce("Signing out…")
  }

  // Staying on the page (no to the question), or the page going into Turbo's cache for Back.
  restore() {
    if (this.originalLabel === undefined) return
    this.label.textContent = this.originalLabel
    this.originalLabel = undefined
    this.button?.removeAttribute("aria-busy")
  }

  get button() {
    return this.element.querySelector("button")
  }

  // The button's words: its label target when it has an icon too, else the button itself.
  get label() {
    return this.hasLabelTarget ? this.labelTarget : this.button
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
