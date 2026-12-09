import { Controller } from "@hotwired/stimulus"

// A Print button in a browser (shared/_print_button; the app uses bridge--print): the page's own print styles leave out
// what's only for the screen.
export default class extends Controller {
  print() { window.print() }
}
