import { Controller } from "@hotwired/stimulus"

// Shows an offline banner and lets other controllers react to connectivity. The magpie says which it is: no signal, or
// a weak one (the device is online but the page is its stored copy until the server answers).
export default class extends Controller {
  static targets = ["banner", "message"]
  static values = { offlineText: String, weakText: String }

  connect() {
    this.update = ({ announce = true } = {}) => {
      // The banner shows also while a page is the copy stored on this device (pwa/service-worker.js), until the
      // server answers. The events follow the device, so coming back online still sends what's waiting.
      const offline = !navigator.onLine
      const banner = offline || document.body.hasAttribute("data-offline-copy")
      this.bannerTarget.hidden = !banner
      if (banner && this.hasMessageTarget && this.offlineTextValue) this.messageTarget.textContent = offline ? this.offlineTextValue : this.weakTextValue
      document.documentElement.classList.toggle("is-offline", banner)
      if (announce) window.dispatchEvent(new CustomEvent(offline ? "app:offline" : "app:online"))
    }
    // Only the device going on or offline (and opening a page) is announced; a page's stored copy coming and going
    // just shows or hides the banner.
    this.changed = () => this.update()
    this.bannerOnly = () => this.update({ announce: false })
    window.addEventListener("online", this.changed)
    window.addEventListener("offline", this.changed)
    window.addEventListener("app:connection-changed", this.bannerOnly)
    document.addEventListener("turbo:render", this.bannerOnly)
    this.update()
  }

  disconnect() {
    window.removeEventListener("online", this.changed)
    window.removeEventListener("offline", this.changed)
    window.removeEventListener("app:connection-changed", this.bannerOnly)
    document.removeEventListener("turbo:render", this.bannerOnly)
  }
}
