import { Controller } from "@hotwired/stimulus"

// Page-level behaviour: the mobile "More" sheet and the "/" search shortcut.
export default class extends Controller {
  connect() {
    this.keyHandler = (event) => {
      if (event.key !== "/" || event.metaKey || event.ctrlKey) return
      const t = event.target
      // Only where "/" would be typed. On a ticked checkbox or a button it's the shortcut,
      // or the search words that follow land on the checkbox (space ticks it).
      const typing = t.tagName === "INPUT" && !["checkbox", "radio", "button", "submit", "reset", "file", "range", "color", "image"].includes(t.type)
      if (t.isContentEditable || typing || ["TEXTAREA", "SELECT"].includes(t.tagName)) return
      const field = document.querySelector('input[type="search"]')
      event.preventDefault()
      if (field) { field.focus(); field.select() } else {
        const link = document.querySelector('a[href$="/search"]')
        if (link) window.Turbo.visit(link.href)
      }
    }
    window.addEventListener("keydown", this.keyHandler)
  }

  disconnect() { window.removeEventListener("keydown", this.keyHandler) }

  openMore(event) {
    event.preventDefault()
    document.getElementById("more-menu")?.showModal()
  }

  focusSearch() {}
}
