import { Controller } from "@hotwired/stimulus"

// Who's taking it, on Check out: "Someone new" asks for their name; the people who borrow it most are one tap each
// (choice targets, ADR-080), and choosing yourself says so, since that's usually a mistake (me: "user:<id>").
export default class extends Controller {
  static targets = ["select", "newName", "choice", "you"]
  static values = { me: String }

  toggle() {
    const isNew = this.selectTarget.value === "new"
    this.newNameTarget.hidden = !isNew
    this.newNameTarget.required = isNew
    if (isNew) this.newNameTarget.focus()
    this.mark()
  }

  choose({ params: { key } }) {
    this.selectTarget.value = key
    this.toggle()
  }

  mark() {
    const value = this.selectTarget.value
    for (const choice of this.choiceTargets) choice.setAttribute("aria-pressed", String(choice.dataset.holderKeyParam === value))
    if (this.hasYouTarget) this.youTarget.hidden = !this.meValue || value !== this.meValue
  }
}
