import { Controller } from "@hotwired/stimulus"

// How much is at the place (and lot) chosen on a stock form (ADR-075). Each place and lot option carries what's there
// (data-available); when the amount is more than that, the form says so as it's typed ("Only 4 ea here"), and where
// stock can't go below zero (block), Save waits until it fits instead of failing after it's sent. Fields marked "skip"
// (Brought back unused, Added, Set to) turn it off while ticked. A lot past its date (data-whole) starts at all of it,
// until the person changes the amount themselves; another lot goes back to where the amount started (start: the
// person's usual amount, ADR-080, else 1).
export default class extends Controller {
  static targets = ["quantity", "place", "lot", "message", "skip"]
  static values = { unit: String, decimals: { type: Number, default: 4 }, block: Boolean, start: { type: String, default: "1" } }

  connect() { this.check() }

  // The person changed the amount (typing, − or +): a lot or reason chosen later doesn't change it.
  typed() {
    if (!this.setting) this.touched = true
    this.check()
  }

  lotChanged() {
    if (!this.touched && this.hasLotTarget) {
      const option = this.lotTarget.selectedOptions[0]
      const expired = this.element.querySelector("input[name='reason'][value='expired']:checked")
      if (option) this.setQuantity("whole" in option.dataset || expired ? option.dataset.available : this.startValue)
    }
    this.check()
  }

  // Throwing out because it expired: all of the lot, unless the amount was already changed.
  reasonChanged(event) {
    if (event.target.value === "expired" && !this.touched && this.hasLotTarget) {
      const option = this.lotTarget.selectedOptions[0]
      if (option?.dataset.available) this.setQuantity(option.dataset.available)
    }
    this.check()
  }

  setQuantity(value) {
    if (!this.hasQuantityTarget || value === undefined) return
    this.setting = true
    this.quantityTarget.value = value
    this.quantityTarget.dispatchEvent(new Event("input", { bubbles: true }))
    this.setting = false
  }

  // What's at the chosen lot, else the chosen place; null when the form doesn't say.
  get available() {
    const lot = this.hasLotTarget && !this.lotTarget.disabled && !this.lotTarget.closest("[hidden]") ? this.lotTarget.selectedOptions[0] : null
    const source = lot?.dataset.available !== undefined ? lot : (this.hasPlaceTarget ? this.placeTarget.selectedOptions[0] : null)
    const value = source?.dataset.available
    return value === undefined || value === "" ? null : Number(value)
  }

  check() {
    if (!this.hasQuantityTarget || !this.hasMessageTarget) return
    const skip = this.skipTargets.some(field => field.checked)
    const wanted = Number(String(this.quantityTarget.value).trim().replace(/,/g, ""))
    const have = this.available
    const short = !skip && have !== null && Number.isFinite(wanted) && wanted > have
    const text = short ? (have > 0 ? `Only ${this.format(have)} here` : "None here") : ""
    this.messageTarget.textContent = text
    this.messageTarget.hidden = !short
    if (short) this.quantityTarget.setAttribute("aria-invalid", "true")
    else this.quantityTarget.removeAttribute("aria-invalid")
    if (this.blockValue) this.quantityTarget.setCustomValidity(text)
  }

  format(value) {
    const number = value.toLocaleString("en-US", { maximumFractionDigits: this.decimalsValue })
    return this.unitValue ? `${number} ${this.unitValue}` : number
  }
}
