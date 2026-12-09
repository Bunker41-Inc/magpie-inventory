import { Controller } from "@hotwired/stimulus"

// Add item: as the name, SKU, barcode or part numbers are filled in, warns about items already kept that this one would
// repeat (ItemsController#duplicates, ADR-073). Only a warning: the form still saves. Offline, it says nothing.
export default class extends Controller {
  static targets = ["warning"]
  static values = { url: String, delay: { type: Number, default: 400 } }

  connect() { this.check() }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  queue() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.check(), this.delayValue)
  }

  async check() {
    const params = new URLSearchParams()
    for (const [name, field] of Object.entries(this.fields)) {
      const value = field?.value?.trim()
      if (value) params.set(name, value)
    }
    const key = params.toString()
    if (key === this.last) return
    this.last = key
    this.request?.abort()
    if (!key) return this.show("")
    this.request = new AbortController()
    try {
      const response = await fetch(`${this.urlValue}?${key}`, { headers: { Accept: "text/html" }, signal: this.request.signal })
      if (response.ok) this.show(await response.text())
    } catch {
      // Offline or replaced by a newer check: leave what's shown.
    }
  }

  show(html) {
    this.warningTarget.innerHTML = html
    this.warningTarget.hidden = !html.trim()
  }

  get fields() {
    const form = this.element
    return {
      name: form.querySelector("[name='item[name]']"),
      sku: form.querySelector("[name='item[sku]']"),
      barcode: form.querySelector("[name='barcode']"),
      vendor_sku: form.querySelector("[name='item[vendor_sku]']"),
      part_numbers: form.querySelector("[name='item[part_numbers_text]']")
    }
  }
}
