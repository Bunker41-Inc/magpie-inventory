import { Controller } from "@hotwired/stimulus"

// Shows an offline banner and lets other controllers react to connectivity.
export default class extends Controller {
  static targets = ["banner", "message"]

  connect() {
    this.update = () => {
      // The banner shows also while a page is the copy stored on this device (pwa/service-worker.js), until the
      // server answers. The events follow the device, so coming back online still sends what's waiting.
      const offline = !navigator.onLine
      const banner = offline || document.body.hasAttribute("data-offline-copy")
      this.bannerTarget.hidden = !banner
      document.documentElement.classList.toggle("is-offline", banner)
      window.dispatchEvent(new CustomEvent(offline ? "app:offline" : "app:online"))
    }
    window.addEventListener("online", this.update)
    window.addEventListener("offline", this.update)
    window.addEventListener("app:connection-changed", this.update)
    document.addEventListener("turbo:render", this.update)
    this.update()
  }

  disconnect() {
    window.removeEventListener("online", this.update)
    window.removeEventListener("offline", this.update)
    window.removeEventListener("app:connection-changed", this.update)
    document.removeEventListener("turbo:render", this.update)
  }
}
