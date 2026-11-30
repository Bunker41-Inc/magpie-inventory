import { Controller } from "@hotwired/stimulus"

// Opens a guide's screenshot larger in a dialog (ADR-039). Without JavaScript
// the link opens the image itself.
export default class extends Controller {
  static targets = ["dialog", "body"]

  open(event) {
    if (!this.hasDialogTarget || typeof this.dialogTarget.showModal !== "function") return
    event.preventDefault()
    const link = event.currentTarget
    const picture = link.querySelector("picture, img")
    if (!picture) return
    const copy = picture.cloneNode(true)
    copy.querySelectorAll("img").forEach((img) => { img.loading = "eager"; img.removeAttribute("width"); img.removeAttribute("height") })
    if (copy.tagName === "IMG") { copy.loading = "eager"; copy.removeAttribute("width"); copy.removeAttribute("height") }
    this.bodyTarget.replaceChildren(copy)
    this.dialogTarget.setAttribute("aria-label", link.querySelector("img")?.alt || "Screenshot")
    this.opener = link
    this.dialogTarget.showModal()
  }

  // A click on the dimmed area around the picture closes it.
  backdrop(event) {
    if (event.target === this.dialogTarget) this.dialogTarget.close()
  }

  closed() {
    this.bodyTarget.replaceChildren()
    this.opener?.focus()
  }
}
