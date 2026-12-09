import { Controller } from "@hotwired/stimulus"

// Using a kit (usage/_kit): each line comes from its own place, whose option says how much is there (data-usable: all
// of it, or the biggest lot for a lot-tracked item). As amounts and places change, a line that's short where it's
// coming from says so, and so does the line above Use kit, before anything is saved. The server checks again.
const list = new Intl.ListFormat("en-CA", { type: "conjunction" })

function amount(text) {
  const value = String(text || "").trim().replace(/,/g, "")
  return /^\d*\.?\d+$/.test(value) ? Number(value) : null
}

// Quantity.format: thousands separators, up to four decimal places.
function format(n) {
  return n.toLocaleString("en-US", { maximumFractionDigits: 4 })
}

export default class extends Controller {
  static targets = ["line", "summary"]

  connect() { this.refresh() }

  refresh() {
    const short = []
    for (const line of this.lineTargets) {
      const wanted = amount(line.querySelector("[data-role='amount']")?.value)
      const place = line.querySelector("[data-role='place']")
      const chosen = place?.tagName === "SELECT" ? place.selectedOptions[0] : place
      const usable = Number(chosen?.dataset.usable || 0)
      const here = Number(chosen?.dataset.here || 0)
      const message = line.querySelector("[data-role='short']")
      const isShort = wanted !== null && wanted > 0 && usable < wanted
      if (message) {
        message.hidden = !isShort
        message.textContent = !isShort ? "" : usable > 0
          ? `Only ${format(usable)} ${line.dataset.unit} ${line.dataset.lots === "true" && here > usable ? "in one lot " : ""}there`
          : "None there"
      }
      if (isShort) short.push(line.dataset.name)
    }
    if (!this.hasSummaryTarget) return
    this.summaryTarget.hidden = short.length === 0
    this.summaryTarget.textContent = short.length === 0 ? ""
      : `Not enough ${list.format(short)} where ${short.length === 1 ? "it's" : "they're"} coming from. Choose another place or change how much.`
  }
}
