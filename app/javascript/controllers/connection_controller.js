import { Controller } from "@hotwired/stimulus"

// Shows an offline banner and lets other controllers react to connectivity.
export default class extends Controller {
  static targets = ["banner", "message"]

  connect() {
    this.update = () => {
      const offline = !navigator.onLine
      this.bannerTarget.hidden = !offline
      document.documentElement.classList.toggle("is-offline", offline)
      window.dispatchEvent(new CustomEvent(offline ? "app:offline" : "app:online"))
    }
    window.addEventListener("online", this.update)
    window.addEventListener("offline", this.update)
    this.update()
  }

  disconnect() {
    window.removeEventListener("online", this.update)
    window.removeEventListener("offline", this.update)
  }
}
