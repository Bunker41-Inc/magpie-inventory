import { Controller } from "@hotwired/stimulus"

// A guide's "On this page" list (ADR-039): marks the section being read,
// and keeps the guides' sidebar scrolled to the guide that's open.
export default class extends Controller {
  static targets = ["link"]

  connect() {
    this.headings = this.linkTargets.map((link) => document.getElementById(decodeURIComponent(link.hash.slice(1)))).filter(Boolean)
    this.onScroll = () => { if (!this.frame) this.frame = requestAnimationFrame(() => { this.frame = null; this.update() }) }
    window.addEventListener("scroll", this.onScroll, { passive: true })
    this.update()
    const sidebar = document.querySelector("[data-help-sidebar]")
    const current = sidebar?.querySelector("[aria-current=page]")
    if (sidebar && current) sidebar.scrollTop = current.offsetTop - sidebar.clientHeight / 3
  }

  disconnect() {
    window.removeEventListener("scroll", this.onScroll)
    if (this.frame) cancelAnimationFrame(this.frame)
  }

  update() {
    const line = 140
    let active = null
    for (const heading of this.headings) {
      if (heading.getBoundingClientRect().top <= line) active = heading
      else break
    }
    if (this.headings.length && window.innerHeight + window.scrollY >= document.body.scrollHeight - 4) active = this.headings.at(-1)
    active ||= this.headings[0]
    this.linkTargets.forEach((link) => {
      if (active && link.hash === `#${active.id}`) link.setAttribute("aria-current", "location")
      else link.removeAttribute("aria-current")
    })
  }
}
