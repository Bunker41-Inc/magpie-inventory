import { Controller } from "@hotwired/stimulus"

// Large +/- quantity controls and adjustment-mode switching.
export default class extends Controller {
  static targets = ["input", "label", "reason", "reasonField", "note", "noteLabel"]

  get step() { return parseFloat(this.inputTarget.dataset.step || "1") || 1 }
  get decimals() { const s = String(this.step); return s.includes(".") ? s.split(".")[1].length : 0 }
  get value() { return parseFloat(String(this.inputTarget.value).replace(/,/g, "")) || 0 }

  set(value) {
    const max = parseFloat(this.inputTarget.dataset.max)
    if (!Number.isNaN(max)) value = Math.min(value, max)
    this.inputTarget.value = Math.max(0, value).toFixed(this.decimals)
    this.inputTarget.dispatchEvent(new Event("input", { bubbles: true }))
  }

  increment() { this.set(this.value + this.step) }
  decrement() { this.set(this.value - this.step) }
  max() { const m = parseFloat(this.inputTarget.dataset.max); if (!Number.isNaN(m)) this.set(m) }

  changeMode(event) {
    const mode = event.target.value
    if (this.hasLabelTarget) this.labelTarget.textContent = mode === "set" ? "New quantity" : "Quantity"
    if (this.hasReasonFieldTarget) this.reasonFieldTarget.hidden = mode === "set"
    if (this.hasNoteLabelTarget) this.noteLabelTarget.textContent = mode === "set" ? "Why is it changing?" : "Note"
    if (this.hasNoteTarget) this.noteTarget.required = mode === "set"
    // Parts of the form for some modes only (data-modes="add" / "remove set"):
    // hidden and disabled otherwise, so only the shown fields are sent.
    this.element.querySelectorAll("[data-modes]").forEach(part => {
      const shown = part.dataset.modes.split(" ").includes(mode)
      part.hidden = !shown
      part.querySelectorAll("input, select, textarea").forEach(field => { field.disabled = !shown })
    })
    if (this.hasReasonTarget && mode !== "set") {
      const options = JSON.parse(this.reasonTarget.dataset[mode === "add" ? "addReasons" : "removeReasons"] || "[]")
      this.reasonTarget.innerHTML = ""
      options.forEach(([value, label]) => this.reasonTarget.add(new Option(label, value)))
    }
  }
}
