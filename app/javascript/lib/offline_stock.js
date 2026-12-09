// Moving stock, updating it, logging waste, using it and restocking a place with no connection (ADR-049), drawn from
// what the device keeps (lib/offline_store.js). Each change is queued on the device (lib/offline_changes.js) and
// counts in what it shows straight away; the server applies it when the connection is back, with the same checks as
// online (approvals, lots, negative stock), and anything it refuses is listed on "Waiting to send".
//
// Serial-numbered items need a connection: which units were moved or used is chosen from the server's list.
import { el, quantityText } from "lib/offline_count"
import { lookupCandidates } from "lib/barcode_lookup"
import { queueChange } from "lib/offline_changes"
import { shortTime } from "lib/time_zone"

const native = () => document.body.classList.contains("native")
const RESULTS = 20

function title(text) {
  document.title = text
  return el("h1", { class: `text-[26px] sm:text-[30px] font-bold leading-tight tracking-tight break-words mb-4${native() ? " native-sr-only" : ""}` }, text)
}

function note() {
  return el("p", { class: "mb-4 rounded-xl bg-warning-soft text-warning px-4 py-3 text-[14px]" },
    "No connection: what you save here is kept on this device and sent when you're back online.")
}

function field(label, control, hint) {
  const id = control.id || `offline-${Math.random().toString(36).slice(2, 9)}`
  control.id = id
  return el("div", { class: "field" }, el("label", { for: id, class: "label" }, label), control, hint ? el("p", { class: "hint" }, hint) : null)
}

function select(options, value, { name, required = true } = {}) {
  const node = el("select", { class: "input", name, required })
  for (const [optionValue, label] of options) {
    const option = el("option", { value: optionValue }, label)
    if (String(optionValue) === String(value ?? "")) option.selected = true
    node.append(option)
  }
  return node
}

function numberInput(value = "1") {
  return el("input", { type: "text", inputmode: "decimal", autocomplete: "off", required: true, value, class: "input h-12 text-center text-xl font-semibold tabular-nums" })
}

function textInput(placeholder = "") {
  return el("input", { type: "text", autocomplete: "off", placeholder, class: "input" })
}

const positive = (text) => /^\d+(\.\d+)?$/.test(String(text).trim().replace(/,/g, "")) && Number(String(text).replace(/,/g, "")) > 0
const amount = (text) => String(text).trim().replace(/,/g, "")

// A place and the places inside it (a shelf in an aisle).
const within = (data, locationId, placeId) => {
  const location = data.locationsById.get(Number(locationId))
  return !!location && (location.id === Number(placeId) || (location.ancestor_ids || []).includes(Number(placeId)))
}

// The levels of an item at the places this person may use, with paths: [{ level, path }].
function levelsAt(data, item, places) {
  const allowed = new Set(places.map(Number))
  return (data.levelsByItem.get(item.id) || []).filter(l => allowed.has(l.location_id) && Number(l.quantity) > 0)
}

function perPlace(levels) {
  const totals = new Map()
  for (const level of levels) totals.set(level.location_id, (totals.get(level.location_id) || 0) + Number(level.quantity))
  return totals
}

// Lots at a place with stock, first to expire first.
function lotsAt(levels, locationId) {
  return levels.filter(l => l.location_id === Number(locationId) && (l.lot_id || l.lot_number))
    .sort((a, b) => (a.lot_expires_on || "9999").localeCompare(b.lot_expires_on || "9999") || String(a.lot_number).localeCompare(String(b.lot_number)))
}

function lotLabel(level, item) {
  const expires = level.lot_expires_on ? ` · exp. ${new Date(`${level.lot_expires_on}T00:00:00`).toLocaleDateString(undefined, { month: "short", day: "numeric", year: "numeric" })}` : ""
  return `${level.lot_number}${expires} — ${quantityText(level.quantity, item)}`
}

// As Items::Search matches: every word in the name, SKU, code, or the other numbers and custom field text (search_text).
function matches(item, q) {
  const text = [item.name, item.sku, item.code, item.search_text].filter(Boolean).join(" ").toLowerCase()
  const squashed = text.replace(/[^\p{L}\p{N}]+/gu, "") // "lf11355" finds LF-11355
  const words = q.toLowerCase().match(/[\p{L}\p{N}]+/gu) || []
  if (words.length && words.every(word => text.includes(word) || squashed.includes(word))) return true
  const candidates = new Set(lookupCandidates(q))
  return (item.barcodes || []).some(barcode => lookupCandidates(barcode).some(c => candidates.has(c)))
}

// The item a scanned code is, on this device.
export function itemForCode(data, code) {
  const candidates = new Set(lookupCandidates(code))
  return data.items.find(item => [item.code, ...(item.barcodes || []), ...(item.packs || []).flatMap(p => p.barcodes || [])]
    .some(value => value && lookupCandidates(value).some(c => candidates.has(c)))) || null
}

export class StockScreen {
  constructor(container, { kind, data, config, user, org, icon, changesUrl }) {
    Object.assign(this, { container, kind, data, config, user, org, icon, changesUrl })
    this.places = (config.places || []).map(Number)
    this.paths = data.paths
    this.message = null
  }

  get heading() {
    return { move: "Move stock", adjust: "Update stock", waste: this.config.title || "Log waste", use: this.config.title || "Use stock", restock: "Restock", checkout: "Check out" }[this.kind]
  }

  draw() {
    if (this.kind === "restock") return this.drawRestock()
    this.item ? this.drawForm() : this.drawChooser()
  }

  // A code from the scanner ("choose" mode): the item on this device, if it's here.
  scanned(code) {
    const item = itemForCode(this.data, code)
    if (item) { this.item = item; this.message = null } else { this.message = [`No item with the code ${code} is on this device.`, false] }
    this.draw()
  }

  frame(...children) {
    const status = this.message ? el("p", { class: `mb-4 rounded-xl px-4 py-3 text-[14px] ${this.message[1] ? "bg-success-soft text-success" : "bg-danger-soft text-danger"}`, role: this.message[1] ? "status" : "alert" }, this.message[0]) : null
    const waiting = el("p", { class: "mt-6 text-[14px]" }, el("a", { href: this.changesUrl, class: "link" }, "What's waiting to send"))
    this.container.replaceChildren(title(this.heading), note(), status, ...children, waiting)
  }

  // ---- choosing the item ----------------------------------------------------

  drawChooser(query = "") {
    const search = el("input", { type: "search", id: "offline-item-search", autocomplete: "off", placeholder: "Search name, part number or barcode", class: "input", value: query })
    const results = el("div", { class: "card overflow-hidden divide-line mt-3" })
    const scan = el("button", { type: "button", class: "btn-secondary", "data-action": "scanner#open", "data-scanner-mode-param": "choose" }, this.icon("scan", "size-4"), "Scan")
    const show = () => {
      const q = search.value.trim()
      const allowed = this.places
      const items = this.data.items.filter(item => q ? matches(item, q) : levelsAt(this.data, item, allowed).length > 0).slice(0, RESULTS)
      results.replaceChildren(...items.map(item => {
        const here = levelsAt(this.data, item, allowed).reduce((sum, l) => sum + Number(l.quantity), 0)
        const button = el("button", { type: "button", class: "row-link w-full text-left" },
          el("span", { class: "flex-1 min-w-0" },
            el("span", { class: "block font-medium break-words" }, item.name),
            item.sku ? el("span", { class: "block text-[13px] text-muted" }, item.sku) : null),
          el("span", { class: "font-semibold tabular-nums shrink-0" }, quantityText(here, item)))
        button.addEventListener("click", () => { this.item = item; this.message = null; this.draw() })
        return button
      }))
      results.hidden = items.length === 0
      empty.hidden = items.length > 0
    }
    const empty = el("p", { class: "mt-3 text-muted" }, "Nothing on this device matches. Only items kept here can be found offline.")
    search.addEventListener("input", show)
    this.frame(el("div", { class: "card card-pad" },
      el("label", { for: search.id, class: "label" }, "Find an item"),
      el("div", { class: "flex gap-2" }, search, scan)), results, empty)
    show()
    if (!native()) search.focus()
  }

  // ---- the form for the chosen item ------------------------------------------

  drawForm() {
    const item = this.item
    const header = el("div", { class: "flex items-start justify-between gap-3 mb-4" },
      el("div", { class: "min-w-0" }, el("p", { class: "text-[13px] text-muted" }, "Item"), el("p", { class: "font-semibold text-lg break-words" }, item.name)),
      this.button("Choose another", "btn-ghost btn-sm", () => { this.item = null; this.draw() }))
    if (item.serialized) {
      return this.frame(el("div", { class: "card card-pad" }, header,
        el("p", { class: "text-muted" }, "Serial-numbered items need a connection, to choose which ones. Try again when you're back online.")))
    }
    const form = el("form", { class: "card card-pad space-y-5", novalidate: true }, header)
    const build = { move: () => this.moveFields(form), adjust: () => this.adjustFields(form), waste: () => this.wasteFields(form), use: () => this.useFields(form),
                    checkout: () => this.checkoutFields(form) }[this.kind]
    const submit = build()
    form.addEventListener("submit", (event) => { event.preventDefault(); submit() })
    this.frame(form)
  }

  button(text, className, onClick, type = "button") {
    const node = el("button", { type, class: className }, text)
    if (onClick) node.addEventListener("click", onClick)
    return node
  }

  error(form, message) {
    form.querySelector("[data-role='error']")?.remove()
    form.prepend(el("p", { class: "rounded-lg bg-danger-soft text-danger px-3.5 py-3 text-sm", role: "alert", "data-role": "error" }, message))
  }

  async save(type, payload, label) {
    await queueChange({ user: this.user, org: this.org, type, payload: { item_id: this.item.id, ...payload }, label })
    this.message = [`Saved on this device: ${label}. It's sent when you're back online.`, true]
    this.item = null
    this.onSaved?.()
  }

  // A place to take from: the places this person may use that have some, with how much.
  placeSelect(levels, value, { all = false } = {}) {
    const totals = perPlace(levels)
    const places = all ? this.places : [...totals.keys()]
    const options = places.map(id => [id, `${this.paths.get(id) || "?"}${totals.has(id) ? ` — ${quantityText(totals.get(id), this.item)}` : ""}`])
      .sort((a, b) => a[1].localeCompare(b[1]))
    return select(options, value ?? options[0]?.[0])
  }

  lotSelect(levels, placeId) {
    const lots = lotsAt(levels, placeId)
    return lots.length ? select(lots.map(l => [l.lot_id || `new:${l.lot_number}`, lotLabel(l, this.item)]), lots[0].lot_id || `new:${lots[0].lot_number}`) : null
  }

  // Lot fields that follow the place: re-drawn when it changes.
  lotSlot(levels, placeSelect) {
    const slot = el("div")
    const refresh = () => {
      const lots = this.item.track_lots ? this.lotSelect(levels, placeSelect.value) : null
      slot.replaceChildren(lots ? field("Lot", lots) : (this.item.track_lots ? el("p", { class: "hint" }, "No lots of it there on this device.") : ""))
      slot.lots = lots
    }
    placeSelect.addEventListener("change", refresh)
    refresh()
    return slot
  }

  available(levels, placeId, lot) {
    return levels.filter(l => l.location_id === Number(placeId) && (!lot || String(l.lot_id || `new:${l.lot_number}`) === String(lot)))
      .reduce((sum, l) => sum + Number(l.quantity), 0)
  }

  lotPayload(lot) {
    if (!lot) return {}
    return String(lot).startsWith("new:") ? { lot_number: String(lot).slice(4) } : { lot_id: Number(lot) }
  }

  moveFields(form) {
    const levels = levelsAt(this.data, this.item, this.places)
    if (!levels.length) {
      form.append(el("p", { class: "text-muted" }, "None of it where you can move it from, as far as this device knows."))
      return () => {}
    }
    const from = this.placeSelect(levels)
    const lots = this.lotSlot(levels, from)
    const to = select([["", "Choose a location"], ...this.places.map(id => [id, this.paths.get(id) || "?"]).sort((a, b) => a[1].localeCompare(b[1]))], "")
    const quantity = numberInput()
    const noteInput = textInput("Optional")
    form.append(field("From", from), lots, field("To", to), field("Quantity", quantity), field("Note", noteInput), this.button("Move", "btn-primary btn-lg w-full", null, "submit"))
    return () => {
      const lot = lots.lots?.value
      const have = this.available(levels, from.value, lot)
      if (!to.value) return this.error(form, "Choose where it's going.")
      if (to.value === from.value) return this.error(form, "Choose somewhere other than where it is.")
      if (!positive(quantity.value)) return this.error(form, "Enter how many, like 2 or 2.5.")
      if (Number(amount(quantity.value)) > have) return this.error(form, `Only ${quantityText(have, this.item)} there, as far as this device knows.`)
      if (this.item.track_lots && !lot) return this.error(form, "Choose which lot.")
      const label = `moved ${quantityText(amount(quantity.value), this.item)} of ${this.item.name} from ${this.name(from.value)} to ${this.name(to.value)}`
      this.save("transfer.create", { from_location_id: Number(from.value), to_location_id: Number(to.value), quantity: amount(quantity.value), note: noteInput.value.trim() || null, ...this.lotPayload(lot) }, label)
    }
  }

  name(placeId) { return (this.paths.get(Number(placeId)) || "").split(" › ").at(-1) }

  adjustFields(form) {
    const levels = levelsAt(this.data, this.item, this.places)
    const changes = [["add", "Added"], ["remove", "Removed"], ["set", "Set to"]]
    const group = el("fieldset", {}, el("legend", { class: "label mb-2" }, "What happened?"))
    const radios = el("div", { class: "grid grid-cols-3 gap-2", role: "radiogroup" })
    for (const [value, label] of changes) {
      const input = el("input", { type: "radio", name: "change", value, class: "sr-only" })
      if (value === "add") input.checked = true
      radios.append(el("label", { class: "flex flex-col items-center gap-1 rounded-xl border border-line py-3 cursor-pointer has-[:checked]:border-accent has-[:checked]:bg-accent-soft has-[:checked]:text-accent-ink has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent" },
        input, el("span", { class: "text-[14px] font-medium" }, label)))
    }
    group.append(radios)
    const place = this.placeSelect(levels, null, { all: true })
    const lotSlot = el("div")
    const reasonSlot = el("div")
    const quantity = numberInput()
    const noteInput = textInput("Optional")
    const change = () => form.querySelector("input[name='change']:checked")?.value || "add"
    const refresh = () => {
      const lots = this.item.track_lots && change() !== "add" ? this.lotSelect(levels, place.value) : null
      lotSlot.replaceChildren()
      lotSlot.lots = lots
      lotSlot.newLot = null
      if (this.item.track_lots && change() === "add") {
        const number = textInput("Lot number")
        const expires = el("input", { type: "date", class: "input" })
        lotSlot.newLot = { number, expires }
        lotSlot.append(field("Lot number", number), field("Expires (optional)", expires))
      } else if (lots) lotSlot.append(field("Lot", lots))
      const reasons = (this.config.reasons || {})[change()] || []
      reasonSlot.replaceChildren(field("Reason", select(reasons, reasons[0]?.[0], { name: "reason" })))
      noteInput.placeholder = change() === "set" ? "Why it's changing (needed)" : "Optional"
    }
    radios.addEventListener("change", refresh)
    place.addEventListener("change", refresh)
    form.append(group, field("Where", place), lotSlot, field("Quantity", quantity), reasonSlot, field("Note", noteInput), this.button("Save", "btn-primary btn-lg w-full", null, "submit"))
    refresh()
    return () => {
      const kind = change()
      const lot = lotSlot.lots?.value
      const have = this.available(levels, place.value, lot)
      const q = amount(quantity.value)
      if (!(kind === "set" ? /^\d+(\.\d+)?$/.test(q) : positive(q))) return this.error(form, "Enter how many, like 2 or 2.5.")
      if (kind === "remove" && Number(q) > have) return this.error(form, `Only ${quantityText(have, this.item)} there, as far as this device knows.`)
      if (kind === "set" && !noteInput.value.trim()) return this.error(form, "Say why it's changing, in the note.")
      if (this.item.track_lots && kind === "add" && !lotSlot.newLot?.number.value.trim()) return this.error(form, "Enter the lot number.")
      if (this.item.track_lots && kind !== "add" && !lot) return this.error(form, "Choose which lot.")
      const reason = form.querySelector("select[name='reason']")?.value
      const payload = { location_id: Number(place.value), change: kind, quantity: q, reason, note: noteInput.value.trim() || null, ...this.lotPayload(lot) }
      if (lotSlot.newLot) Object.assign(payload, { lot_number: lotSlot.newLot.number.value.trim(), lot_expires_on: lotSlot.newLot.expires.value || null })
      // "Set to" says what the device saw, so the server refuses it if the stock moved meanwhile (ADR-019).
      if (kind === "set") payload.expected_quantity = String(have)
      const words = { add: `added ${quantityText(q, this.item)} of ${this.item.name} at ${this.name(place.value)}`,
                      remove: `removed ${quantityText(q, this.item)} of ${this.item.name} at ${this.name(place.value)}`,
                      set: `set ${this.item.name} at ${this.name(place.value)} to ${quantityText(q, this.item)}` }
      this.save("adjustment.create", payload, words[kind])
    }
  }

  wasteFields(form) {
    const levels = levelsAt(this.data, this.item, this.places)
    if (!levels.length) {
      form.append(el("p", { class: "text-muted" }, "None of it where you work, as far as this device knows."))
      return () => {}
    }
    const place = this.placeSelect(levels)
    const lots = this.lotSlot(levels, place)
    const quantity = numberInput()
    const reasons = el("fieldset", {}, el("legend", { class: "label mb-2" }, this.config.question || "Why?"),
      el("div", { class: "grid grid-cols-2 gap-2" }, (this.config.reasons || []).map(([value, label]) =>
        el("label", { class: "flex items-center gap-2 rounded-xl border border-line px-3 min-h-12 cursor-pointer has-[:checked]:border-accent has-[:checked]:bg-accent-soft has-[:checked]:text-accent-ink has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent" },
          el("input", { type: "radio", name: "reason", value, class: "sr-only" }), el("span", { class: "text-[14px] font-medium" }, label)))))
    const noteInput = textInput("Optional")
    form.append(field("Quantity", quantity), reasons, field("From", place), lots, field("Note", noteInput), this.button(this.heading, "btn-primary btn-lg w-full", null, "submit"))
    return () => {
      const lot = lots.lots?.value
      const have = this.available(levels, place.value, lot)
      const reason = form.querySelector("input[name='reason']:checked")?.value
      if (!positive(quantity.value)) return this.error(form, "Enter how many, like 2 or 2.5.")
      if (!reason) return this.error(form, this.config.missing || "Choose why.")
      if (Number(amount(quantity.value)) > have) return this.error(form, `Only ${quantityText(have, this.item)} there, as far as this device knows.`)
      if (this.item.track_lots && !lot) return this.error(form, "Choose which lot.")
      const reasonLabel = (this.config.reasons || []).find(([value]) => value === reason)?.[1] || reason
      this.save("adjustment.create", { location_id: Number(place.value), change: "remove", quantity: amount(quantity.value), reason, note: noteInput.value.trim() || null, ...this.lotPayload(lot) },
        `logged ${quantityText(amount(quantity.value), this.item)} of ${this.item.name} as ${reasonLabel.toLowerCase()}`)
    }
  }

  useFields(form) {
    const levels = levelsAt(this.data, this.item, this.places)
    // Where staff use stock on jobs, the work order or RO number it went on (ADR-064).
    const jobReference = this.config.job_reference ? textInput("Optional: a work order or RO number") : null
    if (jobReference) jobReference.maxLength = 60
    const place = this.placeSelect(levels, null, { all: true })
    const lots = this.lotSlot(levels, place)
    const quantity = numberInput()
    const back = el("input", { type: "checkbox", class: "checkbox" })
    const noteInput = textInput("Optional")
    form.append(field("Quantity", quantity), field("From", place), lots,
      el("label", { class: "flex items-center gap-3 min-h-11 text-[14px]" }, back, "Brought back unused"),
      jobReference ? field("Job reference", jobReference) : null, field("Note", noteInput), this.button(this.heading, "btn-primary btn-lg w-full", null, "submit"))
    return () => {
      const lot = lots.lots?.value
      const returning = back.checked
      const have = this.available(levels, place.value, lot)
      if (!positive(quantity.value)) return this.error(form, "Enter how many, like 2 or 2.5.")
      if (!returning && Number(amount(quantity.value)) > have) return this.error(form, `Only ${quantityText(have, this.item)} there, as far as this device knows.`)
      if (this.item.track_lots && !lot) return this.error(form, "Choose which lot.")
      const reference = jobReference?.value.trim().replace(/\s+/g, " ") || null
      this.save("adjustment.create", { location_id: Number(place.value), change: returning ? "add" : "remove", reason: returning ? "return" : "usage", quantity: amount(quantity.value),
        job_reference: reference, note: noteInput.value.trim() || null, ...this.lotPayload(lot) },
        `${returning ? "brought back" : "used"} ${quantityText(amount(quantity.value), this.item)} of ${this.item.name}${reference ? ` (${reference})` : ""}`)
    }
  }

  // Lending something out (CheckoutsController, ADR-053): to whom, from where, until when.
  checkoutFields(form) {
    const levels = levelsAt(this.data, this.item, this.places)
    if (!levels.length) {
      form.append(el("p", { class: "text-muted" }, "None of it where you can lend it from, as far as this device knows."))
      return () => {}
    }
    const holders = this.config.holders || []
    const who = select([["", "Choose who"], ...holders, ["new", "Someone new"]], "", { required: false })
    const newName = textInput("Their name")
    const newSlot = el("div", { hidden: true }, field("Name", newName))
    who.addEventListener("change", () => { newSlot.hidden = who.value !== "new" })
    const place = this.placeSelect(levels)
    const lots = this.lotSlot(levels, place)
    const quantity = numberInput()
    const due = el("input", { type: "date", class: "input", value: this.config.due_on || "" })
    const condition = textInput("Optional")
    const noteInput = textInput("Optional")
    form.append(field("Who's taking it", who), newSlot, field("From", place), lots, field("Quantity", quantity),
      field("Due back", due), field("Condition", condition), field("Note", noteInput), this.button("Check out", "btn-primary btn-lg w-full", null, "submit"))
    return () => {
      const lot = lots.lots?.value
      const have = this.available(levels, place.value, lot)
      if (!who.value) return this.error(form, "Choose who it's going to.")
      if (who.value === "new" && !newName.value.trim()) return this.error(form, "Enter their name.")
      if (!positive(quantity.value)) return this.error(form, "Enter how many, like 2 or 2.5.")
      if (Number(amount(quantity.value)) > have) return this.error(form, `Only ${quantityText(have, this.item)} there, as far as this device knows.`)
      if (this.item.track_lots && !lot) return this.error(form, "Choose which lot.")
      const to = who.value === "new" ? newName.value.trim() : holders.find(([value]) => value === who.value)?.[1].replace(/ \(team\)$/, "")
      this.save("checkout.create", { location_id: Number(place.value), quantity: amount(quantity.value), holder: who.value || null, new_person_name: who.value === "new" ? newName.value.trim() : null,
        due_at: due.value || null, condition_out: condition.value.trim() || null, notes: noteInput.value.trim() || null, ...this.lotPayload(lot) },
        `checked out ${quantityText(amount(quantity.value), this.item)} of ${this.item.name} to ${to}`)
    }
  }

  // ---- restocking a place to its minimums (RestockController) ------------------

  drawRestock() {
    const data = this.data
    const allowed = new Set(this.places)
    const withMinimums = [...new Set(data.minimums.filter(m => allowed.has(m.location_id)).map(m => m.location_id))]
      .sort((a, b) => (data.locationsById.get(a)?.kind === "vehicle" ? 0 : 1) - (data.locationsById.get(b)?.kind === "vehicle" ? 0 : 1) || (this.paths.get(a) || "").localeCompare(this.paths.get(b) || ""))
    if (!withMinimums.length) {
      return this.frame(el("div", { class: "card card-pad text-muted" }, "No place you stock has its own minimums on this device."))
    }
    if (!withMinimums.includes(Number(this.placeId))) this.placeId = withMinimums.includes(Number(this.config.place_id)) ? Number(this.config.place_id) : withMinimums[0]
    const placeSelect = select(withMinimums.map(id => [id, this.paths.get(id) || "?"]), this.placeId)
    placeSelect.addEventListener("change", () => { this.placeId = Number(placeSelect.value); this.message = null; this.draw() })
    const needs = this.needsFor(this.placeId)
    const list = el("div", { class: "card overflow-hidden divide-line" })
    for (const need of needs) {
      const row = el("div", { class: "row flex-wrap" },
        el("span", { class: "flex-1 min-w-0" },
          el("span", { class: "block font-medium break-words" }, need.item.name),
          el("span", { class: "block text-[13px] text-muted" }, `${quantityText(need.onHand, need.item)} here · minimum ${quantityText(need.min, need.item)}`)),
        need.source
          ? this.button(`Move ${quantityText(need.quantity, need.item)} from ${this.name(need.source.location_id)}`, "btn-secondary btn-sm", () => this.restock([need]))
          : el("span", { class: "text-[13px] text-muted" }, "None spare where you work"))
      list.append(row)
    }
    const movable = needs.filter(n => n.source)
    this.frame(el("div", { class: "card card-pad mb-4" }, field("Restock", placeSelect)),
      needs.length ? list : el("div", { class: "card card-pad text-muted" }, "Everything here is at or above its minimum, as far as this device knows."),
      movable.length > 1 ? el("div", { class: "mt-4" }, this.button(`Move all ${movable.length}`, "btn-primary", () => this.restock(movable))) : null)
  }

  // What the place is short of (ReorderLevel#suggested_quantity), and the place with the most spare to take it from.
  needsFor(placeId) {
    const data = this.data
    return data.minimums.filter(m => m.location_id === Number(placeId)).flatMap(minimum => {
      const item = data.itemsById.get(minimum.item_id)
      if (!item) return []
      const levels = data.levelsByItem.get(item.id) || []
      const onHand = levels.filter(l => within(data, l.location_id, placeId)).reduce((sum, l) => sum + Number(l.quantity), 0)
      const min = Number(minimum.min_quantity)
      if (onHand > min) return []
      const shortfall = Math.ceil((min - onHand) * 10 ** (item.decimal_places || 0)) / 10 ** (item.decimal_places || 0)
      const wanted = Math.max(Number(minimum.reorder_quantity || 0), shortfall)
      if (wanted <= 0) return []
      const source = item.serialized ? null : levels.filter(l => this.places.includes(l.location_id) && !within(data, l.location_id, placeId) && Number(l.quantity) > 0)
        .sort((a, b) => Number(b.quantity) - Number(a.quantity))[0]
      return [{ item, onHand, min, source, quantity: source ? Math.min(wanted, Number(source.quantity)) : wanted }]
    }).sort((a, b) => (a.source ? 0 : 1) - (b.source ? 0 : 1) || a.item.name.localeCompare(b.item.name))
  }

  async restock(needs) {
    const moved = []
    for (const need of needs) {
      await queueChange({ user: this.user, org: this.org, type: "transfer.create", label: `moved ${quantityText(need.quantity, need.item)} of ${need.item.name} to ${this.name(this.placeId)}`,
        payload: { item_id: need.item.id, from_location_id: need.source.location_id, to_location_id: Number(this.placeId), quantity: String(need.quantity), ...this.lotPayload(need.source.lot_id || (need.source.lot_number && `new:${need.source.lot_number}`)) } })
      moved.push(`${quantityText(need.quantity, need.item)} ${need.item.name}`)
    }
    this.message = [`Saved on this device: moved ${moved.join(", ")} to ${this.name(this.placeId)}. It's sent when you're back online.`, true]
    this.onSaved?.()
  }
}

// "Waiting to send": what's queued on this device (stock changes and count entries) and what the server couldn't
// apply, with why. Refused changes stay until cleared.
export function drawChanges(container, { stock, counts, onClear }) {
  const pending = [...stock.filter(op => op.status === "pending"), ...counts.filter(op => op.status === "pending")]
  const refused = [...stock, ...counts].filter(op => op.status === "conflict")
  const when = (op) => shortTime(new Date(op.recorded_at || op.body?.recorded_at || op.createdAt), { alwaysDay: true })
  const describe = (op) => op.label ? op.label.charAt(0).toUpperCase() + op.label.slice(1) : `${op.countName || "Count"}: ${op.body?.quantity ?? ""}`
  const list = (ops, extra) => el("ul", { class: "card overflow-hidden divide-line" }, ops.map(op => el("li", { class: "row" },
    el("span", { class: "flex-1 min-w-0" }, el("span", { class: "block font-medium break-words" }, describe(op)),
      el("span", { class: "block text-[13px] text-muted" }, [when(op), extra(op)].filter(Boolean).join(" · "))))))
  const sections = []
  if (refused.length) {
    const clear = el("button", { type: "button", class: "btn-outline btn-sm mt-3" }, "Clear these")
    clear.addEventListener("click", () => onClear(refused))
    sections.push(el("section", { class: "mb-6", "aria-labelledby": "refused-heading" },
      el("h2", { id: "refused-heading", class: "font-semibold mb-1" }, refused.length === 1 ? "1 change couldn't be applied" : `${refused.length} changes couldn't be applied`),
      el("p", { class: "text-[14px] text-muted mb-2" }, "They didn't change stock and won't be sent again. Note anything that still needs doing, then clear them from this device."),
      list(refused, op => op.lastError), clear))
  }
  sections.push(el("section", { "aria-labelledby": "pending-heading" },
    el("h2", { id: "pending-heading", class: "font-semibold mb-2" }, pending.length ? `${pending.length} waiting to send` : "Nothing waiting to send"),
    pending.length ? list(pending, op => op.attempts ? "waiting for a connection" : null) : el("p", { class: "text-muted" }, "Everything made on this device has reached Magpie.")))
  container.replaceChildren(...sections)
}
