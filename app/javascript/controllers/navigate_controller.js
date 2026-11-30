import { Controller } from "@hotwired/stimulus"

// On change, revisit a URL with this field's value as a parameter (keeping the
// page in sync with a select without inline scripts). `carry` copies other
// form values: "formFieldName:paramName".
export default class extends Controller {
  static values = { url: String, param: String, carry: String }

  go() {
    const url = new URL(this.urlValue, window.location.origin)
    url.searchParams.set(this.paramValue, this.element.value)
    if (this.carryValue) {
      const [field, param] = this.carryValue.split(":")
      const checked = this.element.form?.querySelector(`[name="${field}"]:checked`) || this.element.form?.querySelector(`[name="${field}"]`)
      if (checked?.value) url.searchParams.set(param, checked.value)
    }
    window.Turbo.visit(url.toString(), { action: "replace" })
  }
}
