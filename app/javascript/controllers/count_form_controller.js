import { Controller } from "@hotwired/stimulus"

// Shows the scope picker that matches the chosen "what to count" option, and
// asks before starting a very large "Everything" count.
export default class extends Controller {
  static targets = ["panel", "start"]
  static values = { everythingConfirm: String }

  toggle(event) {
    const kind = event.target.value
    this.panelTargets.forEach(panel => { panel.hidden = !panel.dataset.kind.split(" ").includes(kind) })
    if (!this.hasStartTarget) return
    if (kind === "everything" && this.everythingConfirmValue) this.startTarget.dataset.turboConfirm = this.everythingConfirmValue
    else delete this.startTarget.dataset.turboConfirm
  }
}
