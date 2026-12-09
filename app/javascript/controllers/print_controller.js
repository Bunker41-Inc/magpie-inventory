import { Controller } from "@hotwired/stimulus"

// A Print button (the shopping list, ADR-080): the page's own print styles leave out what's only for the screen.
export default class extends Controller {
  print() { window.print() }
}
