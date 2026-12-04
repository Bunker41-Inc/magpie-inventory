import { Controller } from "@hotwired/stimulus"

// Asks the service worker to keep these pages for offline use now, while there's a connection (ADR-051): the
// receiving screen of each delivery on its way, from the Deliveries screen.
export default class extends Controller {
  static values = { urls: Array }

  connect() {
    const worker = navigator.serviceWorker?.controller
    if (worker && navigator.onLine && this.urlsValue.length) worker.postMessage({ type: "warm", urls: this.urlsValue })
  }
}
