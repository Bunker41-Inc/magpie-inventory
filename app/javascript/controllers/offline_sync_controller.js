import { Controller } from "@hotwired/stimulus"
import { OfflineStore } from "lib/offline_store"
import { serverReached } from "lib/pwa"

// Keeps this device's copy of the items, places and stock up to date while there's a connection (ADR-048): when a
// page opens (at most once a minute), on reconnecting, and when asked (an "offline:sync" event, after a change made
// here). Then asks the service worker to keep the item screens and the stock screens this person can use (ADR-049),
// so they open offline even if nobody opened them online.
const EVERY = 60 * 1000

export default class extends Controller {
  static values = { user: String, org: String, url: String, itemsUrl: String, screens: Array, manage: Boolean, auto: { type: Boolean, default: true } }

  connect() {
    this.store = new OfflineStore({ user: this.userValue, org: this.orgValue, url: this.urlValue })
    this.online = () => { if (this.autoValue) this.sync({ force: true }) }
    this.asked = () => this.sync({ force: true })
    window.addEventListener("online", this.online) // the device coming back, not each page announcing it's online
    window.addEventListener("offline:sync", this.asked)
    if (this.autoValue) this.sync()
  }

  disconnect() {
    window.removeEventListener("online", this.online)
    window.removeEventListener("offline:sync", this.asked)
  }

  get key() { return `magpie.offline-synced:${this.userValue}:${this.orgValue}` }

  async sync({ force = false } = {}) {
    if (!navigator.onLine) return
    let last = 0
    try { last = Number(localStorage.getItem(this.key) || 0) } catch {}
    if (!force && Date.now() - last < EVERY) return
    try { localStorage.setItem(this.key, String(Date.now())) } catch {}
    try {
      if (!(await this.store.sync())) return
      serverReached()
      window.dispatchEvent(new CustomEvent("offline:synced"))
      this.warm()
    } catch {
      try { localStorage.removeItem(this.key) } catch {} // try again on the next page
    }
  }

  async warm() {
    const worker = navigator.serviceWorker?.controller
    if (!worker) return
    const data = await this.store.all()
    const first = data?.items[0]
    const item = first && `${this.itemsUrlValue}/${first.id}`
    worker.postMessage({ type: "warm", urls: [this.itemsUrlValue, item, this.manageValue && item && `${item}/edit`, ...this.screensValue].filter(Boolean) })
  }
}
