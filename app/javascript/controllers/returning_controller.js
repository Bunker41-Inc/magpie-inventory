import { Controller } from "@hotwired/stimulus"

// Use stock's "Brought back unused" (ADR-075): ticked, the form says what Save will do: the place is "Back to where?"
// and the button "Put back 2 ea", following the amount.
export default class extends Controller {
  static targets = ["toggle", "label", "submit", "quantity"]
  static values = { unit: String }

  connect() {
    if (this.hasLabelTarget) this.labelText = this.labelTarget.textContent
    if (this.hasSubmitTarget) this.submitText = this.submitTarget.value
    this.update()
  }

  update() {
    if (!this.hasToggleTarget) return
    const back = this.toggleTarget.checked
    if (this.hasLabelTarget) this.labelTarget.textContent = back ? this.labelTarget.dataset.returningText : this.labelText
    if (this.hasSubmitTarget) {
      const amount = this.hasQuantityTarget ? String(this.quantityTarget.value).trim() : ""
      this.submitTarget.value = back ? ["Put back", amount || null, amount && this.unitValue ? this.unitValue : null].filter(Boolean).join(" ") : this.submitText
    }
  }
}
