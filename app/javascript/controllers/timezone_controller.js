import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["field"]
  connect() {
    try { if (!this.fieldTarget.value) this.fieldTarget.value = Intl.DateTimeFormat().resolvedOptions().timeZone } catch {}
  }
}
