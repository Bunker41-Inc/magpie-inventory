// Adding and editing an item with no connection (ADR-050), drawn from what the device keeps. Saving queues the
// change (lib/offline_changes.js): the item shows on the device straight away, an added one under the id the device
// gives it ("new:<operation id>"), which later moves and counts can use before it reaches the server.
//
// An edit carries the values the device saw (`base`), so a field someone else changed meanwhile stays as they made
// it: Magpie applies the rest and lists that field under "Waiting to send" with what was typed.
import { el, emptyState } from "lib/offline_count"
import { queueChange } from "lib/offline_changes"
import { itemFromAddress, itemPath } from "lib/offline_items"

const native = () => document.body.classList.contains("native")
const number = (text) => String(text ?? "").trim().replace(/,/g, "")
const isQuantity = (text) => text === "" || /^\d+(\.\d+)?$/.test(text)

function field(label, control, hint) {
  control.id ||= `offline-${Math.random().toString(36).slice(2, 9)}`
  return el("div", { class: "field" }, el("label", { for: control.id, class: "label" }, label), control, hint ? el("p", { class: "hint" }, hint) : null)
}

function input(value = "", attributes = {}) {
  const node = el("input", { type: "text", autocomplete: "off", class: "input", ...attributes })
  node.value = value ?? ""
  return node
}

function select(options, value) {
  const node = el("select", { class: "input" })
  for (const [optionValue, label] of options) {
    const option = el("option", { value: optionValue ?? "" }, label)
    if (String(optionValue ?? "") === String(value ?? "")) option.selected = true
    node.append(option)
  }
  return node
}

// Categories as a flat list with their paths, for a select.
function categoryOptions(categories) {
  const path = (category) => { const names = []; let c = category; while (c) { names.unshift(c.name); c = categories.get(c.parent_id) } return names.join(" › ") }
  return [["", "No category"], ...[...categories.values()].map(c => [c.id, path(c)]).sort((a, b) => a[1].localeCompare(b[1]))]
}

export class ItemForm {
  constructor(container, { kind, data, config, user, org, itemsUrl, changesUrl, params, scanner = null }) {
    Object.assign(this, { container, kind, data, config, user, org, itemsUrl, changesUrl, params, scanner })
  }

  draw(message = null) {
    const editing = this.kind === "item-edit"
    const item = editing ? itemFromAddress(this.data, window.location.pathname.match(/\/items\/(\d+)/)?.[1], this.params) : null
    const heading = editing ? (item ? `Edit ${item.name}` : "Edit item") : "Add item"
    document.title = heading
    const parts = [el("h1", { class: `text-[26px] sm:text-[30px] font-bold leading-tight tracking-tight break-words mb-4${native() ? " native-sr-only" : ""}` }, heading),
      el("p", { class: "mb-4 rounded-xl bg-warning-soft text-warning px-4 py-3 text-[14px]" }, "No connection: what you save here is kept on this device and sent when you're back online.")]
    if (message) parts.push(el("p", { class: "mb-4 rounded-xl bg-success-soft text-success px-4 py-3 text-[14px]", role: "status" }, message[0], " ", message[1] ? el("a", { href: message[1], class: "link" }, "Open it") : null))
    if (editing && !item) {
      parts.push(emptyState("This item isn't on this device", "Items kept for offline use are the ones stocked where you work. Edit it again with a connection."))
    } else {
      parts.push(this.form(item))
    }
    parts.push(el("p", { class: "mt-6 text-[14px]" }, el("a", { href: this.changesUrl, class: "link" }, "What's waiting to send")))
    this.container.replaceChildren(...parts)
  }

  form(item) {
    const editing = !!item
    const name = input(item?.name, { required: true })
    const sku = input(item?.sku)
    const description = el("textarea", { class: "input min-h-20", rows: "3" })
    description.value = item?.description || ""
    const category = select(categoryOptions(this.data.categories), item ? item.category_id : this.params.get("category_id"))
    const minimum = input(item?.min_quantity, { inputmode: "decimal" })
    const reorder = input(item?.reorder_quantity, { inputmode: "decimal" })
    const barcodes = new Set(item?.barcodes || [])
    const barcodeList = el("ul", { class: "flex flex-wrap gap-2" })
    const newBarcode = input("", { placeholder: "Type or scan a barcode", id: "offline-barcode", "data-capture-scanner-target": "field" })
    // The scanner head under the box, as the server draws it (shared/_capture_scanner, ADR-083): one code into the box.
    const head = this.scanner?.() || null
    const scan = head ? el("button", { type: "button", class: "btn-secondary", "data-capture-scanner-target": "button", "data-action": "capture-scanner#toggle", "aria-expanded": "false" }, "Scan") : null
    const showBarcodes = () => barcodeList.replaceChildren(...[...barcodes].map(code => {
      const remove = el("button", { type: "button", class: "link", "aria-label": `Remove barcode ${code}` }, "Remove")
      remove.addEventListener("click", () => { barcodes.delete(code); showBarcodes() })
      return el("li", { class: "flex items-center gap-2 rounded-lg bg-fill px-3 py-1.5 text-[14px] font-mono" }, code, remove)
    }))
    const addBarcode = () => { const code = newBarcode.value.trim(); if (code) barcodes.add(code); newBarcode.value = ""; showBarcodes() }
    newBarcode.addEventListener("change", addBarcode)
    newBarcode.addEventListener("keydown", (event) => { if (event.key === "Enter") { event.preventDefault(); addBarcode() } })
    showBarcodes()

    const form = el("form", { class: "card card-pad space-y-5", novalidate: true },
      field("Name", name), field("SKU", sku),
      el("div", { class: "field", "data-controller": "capture-scanner", "data-action": "scanner:scanned->capture-scanner#scanned scan-head:say->capture-scanner#said scan-head:closed->capture-scanner#closed" },
        el("label", { for: newBarcode.id, class: "label" }, "Barcodes"), barcodeList, el("div", { class: "flex gap-2 mt-2" }, newBarcode, scan), head),
      field("Category", category), field("Description", description),
      el("div", { class: "grid grid-cols-2 gap-3" }, field("Minimum", minimum, "Low when at or below this"), field("Reorder quantity", reorder)))

    // Adding: the unit it's counted in, and starting stock somewhere this person may put it.
    let unit, quantity, place
    if (!editing) {
      const units = this.config.units || []
      unit = select(units.map(u => [u[0], u[1]]), this.config.unit_id)
      quantity = input("", { inputmode: "decimal", placeholder: "0" })
      place = select((this.config.places || []).map(id => [id, this.data.paths.get(id) || "?"]).sort((a, b) => a[1].localeCompare(b[1])), (this.config.places || [])[0])
      form.append(field("Counted in", unit), el("div", { class: "grid grid-cols-2 gap-3" }, field("Starting quantity", quantity), field("At", place)))
    }
    form.append(el("button", { type: "submit", class: "btn-primary btn-lg w-full" }, editing ? "Save" : "Add item"))

    form.addEventListener("submit", async (event) => {
      event.preventDefault()
      addBarcode()
      const error = (text) => {
        form.querySelector("[data-role='error']")?.remove()
        form.prepend(el("p", { class: "rounded-lg bg-danger-soft text-danger px-3.5 py-3 text-sm", role: "alert", "data-role": "error" }, text))
      }
      if (!name.value.trim()) return error("Give it a name.")
      if (![minimum, reorder].every(i => isQuantity(number(i.value)))) return error("Enter the minimum and reorder quantity as numbers, like 4 or 2.5.")
      if (quantity && !isQuantity(number(quantity.value))) return error("Enter the starting quantity as a number, like 12.")
      const values = { name: name.value.trim(), sku: sku.value.trim() || null, description: description.value.trim() || null,
                       category_id: category.value ? Number(category.value) : null, min_quantity: number(minimum.value) || null, reorder_quantity: number(reorder.value) || null }
      if (editing) await this.saveEdit(item, values, barcodes)
      else await this.saveNew(values, barcodes, unit, number(quantity.value), place?.value)
    })
    return form
  }

  async saveNew(values, barcodes, unit, quantity, placeId) {
    const chosen = (this.config.units || []).find(u => String(u[0]) === String(unit.value))
    const payload = { ...values, item_type: this.config.item_type || "consumable", unit_id: Number(unit.value), unit_label: chosen?.[2], decimal_places: chosen?.[3],
                      barcodes: [...barcodes], ...(Number(quantity) > 0 && placeId ? { initial_quantity: quantity, location_id: Number(placeId) } : {}) }
    const id = await queueChange({ user: this.user, org: this.org, type: "item.create", payload, label: `added ${values.name}` })
    this.done(`Saved on this device: ${values.name} added. It's sent when you're back online.`, itemPath(this.itemsUrl, { id: `new:${id}` }))
  }

  // Only what changed, with what the device saw before, for the server to spot fields someone else changed meanwhile.
  async saveEdit(item, values, barcodes) {
    const changes = {}, base = {}
    for (const [field, value] of Object.entries(values)) {
      const before = item[field] ?? null
      if (String(before ?? "") !== String(value ?? "")) { changes[field] = value; base[field] = before }
    }
    const before = new Set(item.barcodes || [])
    const added = [...barcodes].filter(b => !before.has(b))
    const removed = [...before].filter(b => !barcodes.has(b))
    if (!Object.keys(changes).length && !added.length && !removed.length) return this.done("Nothing changed.", itemPath(this.itemsUrl, item))
    await queueChange({ user: this.user, org: this.org, type: "item.update", label: `edited ${values.name}`,
                        payload: { item_id: item.id, changes, base, barcodes_added: added, barcodes_removed: removed } })
    this.done(`Saved on this device: ${values.name}. It's sent when you're back online.`, itemPath(this.itemsUrl, item))
  }

  done(text, link) {
    this.onSaved?.([text, link])
  }
}
