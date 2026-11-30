import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["qr", "barcode"]

  update(event) {
    const qr = event.target.value === "qr"
    this.qrTarget.hidden = !qr
    this.barcodeTarget.hidden = qr
  }
}
