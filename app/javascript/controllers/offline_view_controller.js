import { Controller } from "@hotwired/stimulus"
import { OfflineStore } from "lib/offline_store"
import { drawItems, drawItem } from "lib/offline_items"
import { emptyState } from "lib/offline_count"

// A screen that works with no connection (ADR-048). When the service worker answers with the copy it keeps
// (data-offline-copy on <body>), this draws the screen the address asks for from what the device keeps: the items
// list for any search or filter, any item's page. Offline, a search or filter on the same screen is drawn here
// instead of fetched. While a kind's copy (data-offline-shell) waits to be drawn, it's hidden (application.css).
export default class extends Controller {
  static targets = ["content", "icons"]
  static values = { kind: String, user: String, org: String, itemsUrl: String }

  connect() { this.draw() }

  offline() { return document.body.hasAttribute("data-offline-copy") }

  async draw() {
    if (!this.offline() || !this.hasContentTarget) return
    const data = await new OfflineStore({ user: this.userValue, org: this.orgValue }).all()
    const icon = (name, size = "size-5") => {
      const svg = this.iconsTarget.content.querySelector(`[data-icon="${name}"] svg`)?.cloneNode(true)
      if (svg) svg.setAttribute("class", size)
      return svg || ""
    }
    const options = { itemsUrl: this.itemsUrlValue, icon, params: new URL(window.location.href).searchParams }
    if (!data) {
      this.contentTarget.replaceChildren(emptyState("Nothing is kept on this device yet", "It's kept the next time Magpie opens with a connection."))
    } else if (this.kindValue === "items") {
      drawItems(this.contentTarget, data, options)
      this.syncSearch(options.params)
    } else if (this.kindValue === "item") {
      drawItem(this.contentTarget, data, { ...options, id: window.location.pathname.match(/\/items\/(\d+)/)?.[1] })
    }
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
