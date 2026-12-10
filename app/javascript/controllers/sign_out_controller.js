import { Controller } from "@hotwired/stimulus"
import { clearDeviceData } from "lib/pwa"

// How long signing out waits to count what's still waiting to be sent, and to clear the device, before going on.
const PATIENCE = 2000
const within = (promise, otherwise) => Promise.race([promise, new Promise(resolve => setTimeout(() => resolve(otherwise), PATIENCE))])

// Signing out wipes device-local offline data and the native queue/token so
// the next person on this device can't see or send it. If work is still
// waiting to sync, the person is warned first — nothing disappears silently.
// It always goes ahead: a device that can't say what's waiting asks anyway,
// and clearing that takes too long carries on as the page leaves. All this can
// take a few seconds, so a sheet over the page says "Signing out…" from the tap
// (a button's own words changing went unnoticed under the finger that tapped it).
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

  // The sheet, modal so nothing behind it can be tapped meanwhile; the button's words change too, as
  // data-turbo-submits-with does for other buttons once their form is sent.
  showBusy() {
    const label = this.label
    if (!label || this.originalLabel !== undefined) return
    this.originalLabel = label.textContent
    label.textContent = "Signing out…"
    this.button?.setAttribute("aria-busy", "true")
    this.sheet = this.buildSheet()
    document.body.append(this.sheet)
    this.sheet.showModal()
  }

  // Staying on the page (no to the question), or the page going into Turbo's cache for Back.
  restore() {
    this.sheet?.close()
    this.sheet?.remove()
    this.sheet = null
    if (this.originalLabel === undefined) return
    this.label.textContent = this.originalLabel
    this.originalLabel = undefined
    this.button?.removeAttribute("aria-busy")
  }

  buildSheet() {
    const sheet = document.createElement("dialog")
    sheet.className = "sheet"
    sheet.dataset.signingOut = ""
    sheet.setAttribute("aria-labelledby", "signing-out-title")
    sheet.setAttribute("aria-describedby", "signing-out-text")
    sheet.innerHTML = `
      <div class="w-full h-full flex items-center justify-center p-6">
        <div class="sheet-panel w-full max-w-xs bg-surface rounded-2xl shadow-pop px-6 py-7 flex flex-col items-center gap-3 text-center">
          <svg class="size-10 animate-spin text-accent" viewBox="0 0 24 24" fill="none" aria-hidden="true">
            <circle cx="12" cy="12" r="10" stroke="currentColor" stroke-opacity="0.2" stroke-width="2.5"></circle>
            <path d="M22 12a10 10 0 0 0-10-10" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"></path>
          </svg>
          <h2 id="signing-out-title" class="text-[19px] font-semibold text-ink">Signing out…</h2>
          <p id="signing-out-text" class="text-[15px] text-muted">Clearing what this device keeps for working offline. This takes a few seconds.</p>
        </div>
      </div>`
    // Escape would close it while signing out carries on.
    sheet.addEventListener("cancel", event => event.preventDefault())
    return sheet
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
