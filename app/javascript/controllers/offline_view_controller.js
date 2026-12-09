import { Controller } from "@hotwired/stimulus"
import { OfflineStore } from "lib/offline_store"
import { drawItems, drawItem } from "lib/offline_items"
import { StockScreen, drawChanges, carriedValues } from "lib/offline_stock"
import { ItemForm } from "lib/offline_item_form"
import { changesOutbox, itemKey } from "lib/offline_changes"
import { Outbox } from "lib/outbox"
import { emptyState } from "lib/offline_count"

// A screen that works with no connection (ADR-048, ADR-049). When the service worker answers with the copy it keeps
// (data-offline-copy on <body>), or the connection goes while it's open, this draws the screen the address asks for
// from what the device keeps: the items list for any search or filter, any item's page, and the stock screens (move,
// update stock, waste, use, restock), whose changes queue on the device. "Waiting to send" is always drawn here.
// Offline, a search or filter on the same screen is drawn here instead of fetched. While a kind's copy
// (data-offline-shell) waits to be drawn, it's hidden (application.css). A stock form open when the connection goes is
// drawn here with what was on it (ADR-075), and once what was saved here is sent, it says so.
const STOCK = ["move", "adjust", "waste", "use", "restock", "checkout"]
const FORMS = ["item-new", "item-edit"]

export default class extends Controller {
  static targets = ["content", "icons", "scanner"]
  static values = { kind: String, user: String, org: String, itemsUrl: String, mutationsUrl: String, changesUrl: String, config: Object }

  connect() {
    this.wentOffline = () => {
      if (!STOCK.includes(this.kindValue) && !FORMS.includes(this.kindValue)) return
      if (!this.hasContentTarget || this.contentTarget.hasAttribute("data-offline-drawn")) return this.screen?.connectionChanged()
      // The server's form, as it was: its item, places, amount and job reference carry over (ADR-075).
      if (STOCK.includes(this.kindValue)) this.carried = carriedValues(this.contentTarget, new URL(window.location.href).searchParams)
      this.draw()
    }
    this.cameBack = () => this.screen?.connectionChanged()
    this.changed = () => {
      if (this.kindValue === "changes") this.draw()
      this.screen?.refreshSent()
    }
    window.addEventListener("offline", this.wentOffline)
    window.addEventListener("online", this.cameBack)
    window.addEventListener("offline:changes-updated", this.changed)
    window.addEventListener("offline:changes-sent", this.changed)
    this.draw()
  }

  disconnect() {
    window.removeEventListener("offline", this.wentOffline)
    window.removeEventListener("online", this.cameBack)
    window.removeEventListener("offline:changes-updated", this.changed)
    window.removeEventListener("offline:changes-sent", this.changed)
  }

  offline() { return document.body.hasAttribute("data-offline-copy") || (!navigator.onLine && (STOCK.includes(this.kindValue) || FORMS.includes(this.kindValue))) }

  icon = (name, size = "size-5") => {
    const svg = this.iconsTarget.content.querySelector(`[data-icon="${name}"] svg`)?.cloneNode(true)
    if (svg) svg.setAttribute("class", size)
    return svg || ""
  }

  async draw() {
    if (!this.hasContentTarget) return
    if (this.kindValue === "changes") return this.drawChanges()
    if (!this.offline()) return
    const data = await new OfflineStore({ user: this.userValue, org: this.orgValue }).all()
    const options = { itemsUrl: this.itemsUrlValue, icon: this.icon, params: new URL(window.location.href).searchParams }
    if (!data) {
      this.contentTarget.replaceChildren(emptyState("Nothing is kept on this device yet", "I keep it here the next time Magpie opens with a connection.", { magpie: true }))
    } else if (this.kindValue === "items") {
      drawItems(this.contentTarget, data, options)
      this.syncSearch(options.params)
    } else if (this.kindValue === "item") {
      drawItem(this.contentTarget, data, { ...options, id: window.location.pathname.match(/\/items\/(\d+)/)?.[1], manage: !!this.configValue.manage })
    } else if (STOCK.includes(this.kindValue)) {
      this.drawStock(data, options.params)
    } else if (FORMS.includes(this.kindValue)) {
      const form = new ItemForm(this.contentTarget, { kind: this.kindValue, data, config: this.configValue, user: this.userValue, org: this.orgValue,
                                                      itemsUrl: this.itemsUrlValue, changesUrl: this.changesUrlValue, params: options.params,
                                                      scanner: this.scanner })
      form.onSaved = (message) => { this.message = message; this.draw() }
      form.draw(this.message)
      this.message = null
    }
    this.contentTarget.setAttribute("data-offline-drawn", "")
  }

  // The stock screen, kept while the page is open: after each save it's drawn again with the change counted in.
  drawStock(data, params) {
    const previous = this.screen
    this.screen = new StockScreen(this.contentTarget, { kind: this.kindValue, data, config: this.configValue, user: this.userValue,
                                                         org: this.orgValue, icon: this.icon, changesUrl: this.changesUrlValue,
                                                         delivery: params.get("return_to") === "deliveries", scanner: this.scanner })
    if (previous) {
      Object.assign(this.screen, { message: previous.message, placeId: previous.placeId, lastSaved: previous.lastSaved, backOnline: previous.backOnline })
    } else {
      // What the server's form had on it when the connection went, else what the address asks for.
      const initial = this.carried || carriedValues(null, params)
      this.carried = null
      if (initial.item_id) this.screen.item = data.itemsById.get(itemKey(initial.item_id)) || null
      this.screen.initial = initial
    }
    this.screen.onSaved = () => this.draw()
    this.screen.draw()
  }

  // The scanner head, as the server draws it: the one that chooses the item (shared/_pick_scanner, mode "choose",
  // ADR-082), or a barcode box's (shared/_capture_scanner, ADR-083).
  scanner = () => this.hasScannerTarget ? this.scannerTarget.content.firstElementChild?.cloneNode(true) : null

  // A code for the chooser, from its head: read, a hand scanner's or a photo's. The head's light answers its own reads.
  scanned(event) {
    const { code, mode, via } = event.detail || {}
    if (mode === "choose" && code && this.screen) this.screen.scanned(code, { light: via === "head" })
  }

  async drawChanges() {
    const stock = changesOutbox(this.userValue, this.orgValue)
    const counts = new Outbox(`${this.userValue}:${this.orgValue}`)
    const list = this.contentTarget.querySelector("[data-offline-changes-list]") || this.contentTarget
    drawChanges(list, {
      stock: await stock.all(), counts: await counts.all(),
      onClear: async (ops) => {
        for (const op of ops) await (op.type ? stock : counts).remove(op.id)
        window.dispatchEvent(new CustomEvent("offline:changes-updated"))
      }
    })
    this.contentTarget.setAttribute("data-offline-drawn", "")
  }

  // Offline, a search or filter on this screen is drawn here, not fetched.
  beforeVisit(event) {
    if (!this.offline()) return
    const url = new URL(event.detail.url, window.location.href)
    if (url.origin !== window.location.origin || url.pathname !== window.location.pathname) return
    event.preventDefault()
    const { navigator } = window.Turbo
    navigator.history.replace(url, navigator.restorationIdentifier)
    this.draw()
  }

  // A refresh in place (the native apps) answered with the copy: draw again.
  pageRendered() { if (this.element.isConnected && this.offline()) this.draw() }

  // The search box and filters, in step with the address (the copy may be of another search).
  syncSearch(params) {
    const form = this.element.querySelector("form")
    if (!form) return
    for (const field of form.elements) {
      if (!field.name || field.type === "submit" || document.activeElement === field) continue
      if (field.type === "checkbox" || field.type === "radio") continue
      field.value = params.get(field.name) || ""
    }
  }
}
