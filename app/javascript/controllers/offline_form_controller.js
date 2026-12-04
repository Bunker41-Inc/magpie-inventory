import { Controller } from "@hotwired/stimulus"
import { queueChange } from "lib/offline_changes"
import { el } from "lib/offline_count"

// A form whose page is kept for offline use (ADR-051): submitted with no connection, what was entered is queued on
// the device as an offline operation (lib/offline_changes.js) and sent when the connection is back, with the same
// checks as submitting it online. Online, the form submits as usual.
//
// Each operation type turns the form's fields into its payload (PAYLOADS); "lines" there are only for what the
// device shows meanwhile, and the server ignores them.
const PAYLOADS = {
  "purchase_order.receive": (form, record) => {
    const data = new FormData(form)
    const pick = (prefix) => Object.fromEntries([...data.entries()].filter(([key, value]) => key.startsWith(`${prefix}[`) && String(value).trim() !== "")
      .map(([key, value]) => [key.slice(prefix.length + 1, -1), String(value).trim()]))
    const quantities = pick("quantities")
    const lines = [...form.querySelectorAll("[data-receive-target='quantity']")].filter(input => quantities[input.dataset.lineId])
      .map(input => ({ line_id: Number(input.dataset.lineId), item_id: Number(input.dataset.itemId), quantity: quantities[input.dataset.lineId], units_per_package: input.dataset.unitsPerPackage }))
    return { purchase_order_id: record, location_id: Number(data.get("location_id")), quantities, lots: pick("lots"), lot_expiries: pick("lot_expiries"),
             serials: pick("serials"), notes: String(data.get("notes") || "").trim() || null, close_short: data.get("close_short") ? "1" : null, lines }
  }
}

PAYLOADS["pick_list.complete"] = (form, record) => ({ pick_list_id: record, shortage_reason: String(new FormData(form).get("shortage_reason") || "").trim() || null })

PAYLOADS["checkout.return"] = (form, record) => {
  const data = new FormData(form)
  return { checkout_id: record, quantity: String(data.get("check_in[quantity]") || "").trim() || null, outcome: data.get("check_in[outcome]") || "returned",
           condition: String(data.get("check_in[condition]") || "").trim() || null, notes: String(data.get("check_in[notes]") || "").trim() || null,
           location_id: Number(data.get("location_id")) || null, item_id: Number(form.dataset.itemId), lot_id: form.dataset.lotId ? Number(form.dataset.lotId) : null }
}

const CHECKS = {
  "purchase_order.receive": (payload) => Object.keys(payload.quantities).length ? null : "Enter how many arrived."
}

export default class extends Controller {
  static values = { type: String, user: String, org: String, record: Number, label: String, changesUrl: String }

  offline() { return !navigator.onLine || document.body.hasAttribute("data-offline-copy") }

  async submit(event) {
    if (!this.offline()) return
    event.preventDefault()
    event.stopImmediatePropagation()
    // Turbo asks before submitting online; offline, ask the same.
    const question = event.submitter?.dataset.turboConfirm
    if (question && !window.confirm(question)) return
    const payload = PAYLOADS[this.typeValue](this.element, this.recordValue)
    const problem = CHECKS[this.typeValue]?.(payload)
    if (problem) return this.say(problem, false)
    await queueChange({ user: this.userValue, org: this.orgValue, type: this.typeValue, payload, label: this.labelValue })
    this.element.reset()
    this.say(`Saved on this device: ${this.labelValue}. It's sent when you're back online.`, true)
  }

  say(text, ok) {
    this.element.querySelector("[data-role='offline-form-message']")?.remove()
    const message = el("p", { class: `rounded-xl px-4 py-3 text-[14px] ${ok ? "bg-success-soft text-success" : "bg-danger-soft text-danger"}`, role: ok ? "status" : "alert", "data-role": "offline-form-message" },
      text, ok ? " " : null, ok ? el("a", { href: this.changesUrlValue, class: "link" }, "What's waiting to send") : null)
    this.element.prepend(message)
    message.scrollIntoView({ block: "nearest" })
  }
}
