import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["select", "newName"]
  toggle() {
    const isNew = this.selectTarget.value === "new"
    this.newNameTarget.hidden = !isNew
    this.newNameTarget.required = isNew
    if (isNew) this.newNameTarget.focus()
  }
}
