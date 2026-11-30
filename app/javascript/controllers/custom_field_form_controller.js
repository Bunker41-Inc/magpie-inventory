import { Controller } from "@hotwired/stimulus"

// Settings › Custom fields: only a dropdown has choices, and a checkbox can't
// be required (unticked is an answer), so those settings follow the type.
export default class extends Controller {
  static targets = ["type", "choices", "required"]

  typeChanged() {
    const type = this.typeTarget.value
    this.choicesTarget.hidden = type !== "dropdown"
    this.requiredTarget.hidden = type === "checkbox"
    if (type === "checkbox") this.requiredTarget.querySelector("input[type=checkbox]").checked = false
  }
}
