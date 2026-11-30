import { Controller } from "@hotwired/stimulus"
import { announce } from "lib/accessibility"

// Toast messages. Read out through the shared announcer (errors assertively).
// Notices fade after a few seconds, pausing while hovered or focused; errors
// stay until dismissed so nobody misses them (WCAG 2.2.1).
export default class extends Controller {
  static values = { timeout: { type: Number, default: 6000 }, kind: { type: String, default: "notice" } }

  connect() {
    announce(this.element.querySelector("[data-toast-message]")?.textContent, { assertive: this.kindValue === "alert", delay: 400 })
    this.pause = () => clearTimeout(this.timer)
    this.resume = () => this.start()
    for (const name of ["mouseenter", "focusin"]) this.element.addEventListener(name, this.pause)
    for (const name of ["mouseleave", "focusout"]) this.element.addEventListener(name, this.resume)
    this.start()
  }

  disconnect() { clearTimeout(this.timer) }

  start() {
    clearTimeout(this.timer)
    if (this.timeoutValue > 0) this.timer = setTimeout(() => this.dismiss(), this.timeoutValue)
  }

  dismiss() {
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.element.style.transition = reduce ? "none" : "opacity .2s, transform .2s"
    this.element.style.opacity = "0"
    if (!reduce) this.element.style.transform = "translateY(-6px)"
    setTimeout(() => this.element.remove(), reduce ? 0 : 200)
  }
}
