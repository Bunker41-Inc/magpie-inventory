import { Controller } from "@hotwired/stimulus"

// A new organization's currency from where the device is (Money.currency_for): its time zone says the country
// (America/Toronto is Canada, so CAD), else its language does (en-GB). Until someone picks one themselves.
export default class extends Controller {
  static values = { zones: Object, oldZones: Object, countries: Object, chosen: Boolean }

  connect() {
    if (this.chosenValue) return
    this.element.addEventListener("change", () => { this.chosenValue = true }, { once: true })
    const currency = this.guess()
    if (currency && [...this.element.options].some(option => option.value === currency)) this.element.value = currency
  }

  guess() {
    let zone = ""
    try { zone = Intl.DateTimeFormat().resolvedOptions().timeZone || "" } catch {}
    if (this.zonesValue[zone]) return this.zonesValue[zone]
    for (const [name, currency] of Object.entries(this.oldZonesValue)) {
      if (name.endsWith("/") ? zone.startsWith(name) : zone === name) return currency
    }
    for (const language of navigator.languages || [navigator.language]) {
      const region = (language || "").match(/[-_]([A-Za-z]{2})\b/)?.[1]?.toUpperCase()
      if (region && this.countriesValue[region]) return this.countriesValue[region]
    }
    return null
  }
}
