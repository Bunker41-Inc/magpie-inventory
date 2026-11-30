import { Controller } from "@hotwired/stimulus"

// Marks an input as a barcode field so hardware scanners type into it.
export default class extends Controller {
  static targets = ["input"]
}
