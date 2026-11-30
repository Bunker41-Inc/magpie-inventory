import { Controller } from "@hotwired/stimulus"

// Refreshes the page (morphing) every few seconds while something is pending.
export default class extends Controller {
  static values = { interval: { type: Number, default: 4000 } }
  connect() { this.timer = setInterval(() => window.Turbo.visit(window.location.href, { action: "replace" }), this.intervalValue) }
  disconnect() { clearInterval(this.timer) }
}
