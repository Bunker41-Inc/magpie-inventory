import { Controller } from "@hotwired/stimulus"

// Items chosen for something (a count), as ticked checkboxes. The item picker
// (mode "add") adds to the list; unticking leaves an item out.
export default class extends Controller {
  static targets = ["list", "empty"]
  static values = { name: String }

  add(event) {
    const { item } = event.detail
    const existing = this.listTarget.querySelector(`input[value="${item.id}"]`)
    if (existing) { existing.checked = true; return }
    const label = document.createElement("label")
    label.className = "flex items-center gap-2 text-[14px] min-h-11"
    const box = document.createElement("input")
    Object.assign(box, { type: "checkbox", name: this.nameValue, value: item.id, checked: true, className: "checkbox" })
    const name = document.createElement("span")
    name.className = "flex-1 min-w-0 break-words"
    name.textContent = item.name
    const quantity = document.createElement("span")
    quantity.className = "text-muted tabular-nums whitespace-nowrap"
    quantity.textContent = `${Number(item.quantity).toLocaleString()} ${item.unit}`
    label.append(box, name, quantity)
    this.listTarget.append(label)
    if (this.hasEmptyTarget) this.emptyTarget.hidden = true
  }
}
