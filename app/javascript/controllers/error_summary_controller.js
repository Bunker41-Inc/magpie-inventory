import { Controller } from "@hotwired/stimulus"

// A form's list of mistakes (the sponsorship inquiry, ADR-097): each link moves focus to its field, not just the view,
// so someone using a keyboard or a screen reader lands where they type. The field's label stays in view above it.
export default class extends Controller {
  focus(event) {
    const id = event.currentTarget.getAttribute("href")?.slice(1)
    const field = id && document.getElementById(id)
    if (!field) return
    event.preventDefault()
    ;(field.labels?.[0] || field).scrollIntoView({ block: "center" })
    field.focus({ preventScroll: true })
  }
}
