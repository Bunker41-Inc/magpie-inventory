import { Controller } from "@hotwired/stimulus"

// On change, revisit a URL with this field's value as a parameter (keeping the
// page in sync with a select without inline scripts). `carry` copies other
// form values, so what's typed survives: "formFieldName:paramName", several
// separated by commas. A checkbox or radio is carried only when ticked.
export default class extends Controller {
  static values = { url: String, param: String, carry: String }

  go() {
    const url = new URL(this.urlValue, window.location.origin)
    url.searchParams.set(this.paramValue, this.element.value)
    for (const pair of this.carryValue.split(",").map(part => part.trim()).filter(Boolean)) {
      const [field, param] = pair.split(":")
      const value = this.valueOf(field)
      if (value) url.searchParams.set(param || field, value)
    }
    window.Turbo.visit(url.toString(), { action: "replace" })
  }

  valueOf(name) {
    const fields = [...(this.element.form?.querySelectorAll(`[name="${name}"]`) || [])].filter(field => !field.disabled)
    if (fields.some(field => field.type === "checkbox" || field.type === "radio")) return fields.find(field => field.checked)?.value
    return fields[0]?.value
  }
}
