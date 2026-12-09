import { Controller } from "@hotwired/stimulus"

// Copies a link (an invite link, ADR-077) and says so. Where the clipboard can't be reached, the link is selected in
// its box so it can be copied by hand.
export default class extends Controller {
  static targets = ["source", "button", "status"]

  async copy() {
    const text = this.sourceTarget.value
    try {
      await navigator.clipboard.writeText(text)
      this.say("Copied")
    } catch {
      this.sourceTarget.focus()
      this.sourceTarget.select()
      this.say("Selected: copy it from the box")
    }
  }

  select() { this.sourceTarget.select() }

  say(message) {
    if (this.hasStatusTarget) this.statusTarget.textContent = message
    if (!this.hasButtonTarget) return
    const label = this.buttonTarget.dataset.label || this.buttonTarget.textContent
    this.buttonTarget.dataset.label = label
    this.buttonTarget.textContent = message === "Copied" ? "Copied" : label
    clearTimeout(this.timer)
    this.timer = setTimeout(() => {
      this.buttonTarget.textContent = label
      if (this.hasStatusTarget) this.statusTarget.textContent = ""
    }, 2500)
  }

  disconnect() { clearTimeout(this.timer) }
}
