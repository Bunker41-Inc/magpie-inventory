// Moving stock, updating it, logging waste, using it and restocking a place with no connection (ADR-049), drawn from
// what the device keeps (lib/offline_store.js). Each change is queued on the device (lib/offline_changes.js) and
// counts in what it shows straight away; the server applies it when the connection is back, with the same checks as
// online (approvals, lots, negative stock), and anything it refuses is listed on "Waiting to send".
//
// The places are offered as online (Locations::Choices, ADR-075): where the item is first, with how much, then this
// person's recent places, then the rest as a tree; taking it starts at their latest place that has some, else where
// most is, and the job reference is today's. A form that was open when the connection went keeps what was on it.
//
// Serial-numbered items need a connection: which units were moved or used is chosen from the server's list.
import { el, quantityText } from "lib/offline_count"
import { lookupCandidates } from "lib/barcode_lookup"
import { queueChange, changesOutbox } from "lib/offline_changes"
import { OfflineStore, todaysJobReference } from "lib/offline_store"
import { shortTime } from "lib/time_zone"

const native = () => document.body.classList.contains("native")
const RESULTS = 20
const CHOSEN_MS = 350 // a scanned item shows on the scanner head's tape for a moment before its form (ADR-082)
const OFFLINE_NOTE = "No connection: what you save here is kept on this device and sent when you're back online."
const ONLINE_NOTE = "Back online: what you save here is sent straight away."

function title(text) {
  document.title = text
  return el("h1", { class: `text-[26px] sm:text-[30px] font-bold leading-tight tracking-tight break-words mb-4${native() ? " native-sr-only" : ""}` }, text)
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

function textInput(placeholder = "", value = "") {
  return el("input", { type: "text", autocomplete: "off", placeholder, class: "input", value: value || null })
}

// Element.append writes null out as text ("null"): leave out the parts a form doesn't have.
const append = (parent, ...nodes) => parent.append(...nodes.filter(node => node !== null && node !== undefined && node !== false))

const positive = (text) => /^\d+(\.\d+)?$/.test(String(text).trim().replace(/,/g, "")) && Number(String(text).replace(/,/g, "")) > 0
const amount = (text) => String(text).trim().replace(/,/g, "")
const today = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}` }
const lotKey = (level) => level.lot_id || `new:${level.lot_number}`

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

// What was on a stock screen's form drawn by the server, to carry over when it's drawn here instead (the connection
// went while it was open), or what the address asks for: the item, places, amount, lot, reason and job reference.
export function carriedValues(container, params) {
  const values = {}
  for (const [key, value] of params || []) values[key] = value
  if (values.from_location_id) values.location_id ||= values.from_location_id
  const form = container?.querySelector("form[method='post']")
  if (!form) return values
  const data = new FormData(form)
  const first = (...names) => names.map(name => data.get(name)).find(value => value !== null && value !== undefined)
  const action = new URL(form.action, window.location.href).searchParams
  Object.assign(values, Object.fromEntries(Object.entries({
    item_id: first("item_id") || action.get("item_id"),
    location_id: first("location_id", "from_location_id"),
    to_location_id: first("to_location_id"),
    quantity: first("quantity", "transfer[quantity]", "adjustment[quantity]", "checkout[quantity]"),
    note: first("note", "transfer[note]", "adjustment[note]", "checkout[notes]"),
    job_reference: first("job_reference", "adjustment[job_reference]"),
    reason: first("reason", "adjustment[reason]"),
    change: first("adjustment[change]"),
    lot_id: first("lot_id"),
    lot_number: first("adjustment[lot_number]"),
    lot_expires_on: first("adjustment[lot_expires_on]"),
    holder: first("holder"),
    new_person_name: first("new_person_name")
  }).filter(([, value]) => value !== null && value !== undefined)))
  values.returned = data.get("returned") === "1" ? "1" : null
  return values
}

export class StockScreen {
  constructor(container, { kind, data, config, user, org, icon, changesUrl, delivery = false, scanner = null }) {
    Object.assign(this, { container, kind, data, config, user, org, icon, changesUrl, delivery, scanner })
    this.places = (config.places || []).map(Number)
    this.paths = data.paths
    this.message = null
    this.initial = {}
  }

  get heading() {
    if (this.kind === "adjust" && this.delivery) return "Add what came in"
    return { move: "Move stock", adjust: "Update stock", waste: this.config.title || "Log waste", use: this.config.title || "Use stock", restock: "Restock", checkout: "Check out" }[this.kind]
  }

  draw() {
    if (this.kind === "restock") return this.drawRestock()
    this.item ? this.drawForm() : this.drawChooser()
  }

  // A code from the scanner ("choose" mode): the item on this device, if it's here. From the scanner head in the
  // chooser (ADR-082) its tape and light say so first ("choose:scan-result"), and one that isn't here leaves the
  // scanner ready for the next.
  scanned(code, { fromHead = false } = {}) {
    const item = itemForCode(this.data, code)
    if (fromHead) {
      window.dispatchEvent(new CustomEvent("choose:scan-result", { detail: item
        ? { known: true, code, state: "found", kind: "item", name: item.name, detail: `${code} · on this device` }
        : { known: false, code, state: "offline", detail: "No item with this code is on this device. Search below instead." } }))
      const head = this.head
      if (item) setTimeout(() => { if (head?.isConnected) { this.item = item; this.message = null; this.draw() } }, CHOSEN_MS)
      return
    }
    if (item) { this.item = item; this.message = null } else { this.message = [`No item with the code ${code} is on this device.`, false] }
    this.draw()
  }

  frame(...children) {
    this.note = el("p", { class: "mb-4 rounded-xl bg-warning-soft text-warning px-4 py-3 text-[14px]" }, OFFLINE_NOTE)
    this.status = el("div")
    this.paintStatus()
    if (this.backOnline) this.connectionChanged()
    const waiting = el("p", { class: "mt-6 text-[14px]" }, el("a", { href: this.changesUrl, class: "link" }, "What's waiting to send"))
    this.container.replaceChildren(...[title(this.heading), this.note, this.status, ...children, waiting].filter(Boolean))
  }

  paintStatus() {
    if (!this.status) return
    this.status.replaceChildren(...(this.message ? [el("p", { class: `mb-4 rounded-xl px-4 py-3 text-[14px] ${this.message[1] ? "bg-success-soft text-success" : "bg-danger-soft text-danger"}`, role: this.message[1] ? "status" : "alert" }, this.message[0])] : []))
  }

  // The connection came back: the note says so (what's saved now is sent at once).
  connectionChanged() {
    this.backOnline = navigator.onLine
    if (!this.note) return
    this.note.textContent = navigator.onLine ? ONLINE_NOTE : OFFLINE_NOTE
    this.note.className = `mb-4 rounded-xl px-4 py-3 text-[14px] ${navigator.onLine ? "bg-info-soft text-info" : "bg-warning-soft text-warning"}`
  }

  // What was saved here last reached Magpie (or couldn't be applied): the message says so.
  async refreshSent() {
    const saved = this.lastSaved
    if (!saved) return
    const ops = (await changesOutbox(this.user, this.org).all()).filter(op => saved.ids.includes(op.id))
    if (ops.some(op => op.status === "pending")) return
    const refused = ops.find(op => op.status === "conflict")
    this.message = refused ? [`Couldn't be applied: ${saved.label}. ${refused.lastError || ""}`.trim(), false] : [`Sent ✓: ${saved.label}.`, true]
    this.lastSaved = null
    this.paintStatus()
  }

  // ---- choosing the item ----------------------------------------------------

  drawChooser(query = "") {
    const search = el("input", { type: "search", id: "offline-item-search", autocomplete: "off", placeholder: "Search name, part number or barcode", class: "input", value: query })
    const results = el("div", { class: "card overflow-hidden divide-line mt-3" })
    // The scanner head, as on the server's screen; a page kept from before it had one opens the full-screen scanner.
    this.head = this.scanner?.() || null
    const scan = this.head ? null : el("button", { type: "button", class: "btn-secondary", "data-action": "scanner#open", "data-scanner-mode-param": "choose" }, this.icon("scan", "size-4"), "Scan")
    const or = this.head ? el("div", { class: "flex items-center gap-3 my-4 text-[13px] text-faint" }, el("span", { class: "flex-1 border-t border-line" }), "or search", el("span", { class: "flex-1 border-t border-line" })) : null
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
    this.frame(el("div", { class: "card card-pad" }, this.head, or,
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
      this.button("Choose another", "btn-ghost btn-sm", () => { this.item = null; this.initial = {}; this.draw() }))
    if (item.serialized) {
      return this.frame(el("div", { class: "card card-pad" }, header,
        el("p", { class: "text-muted" }, "Serial-numbered items need a connection, to choose which ones. Try again when you're back online.")))
    }
    const form = el("form", { class: "card card-pad space-y-5", novalidate: true }, header)
    const build = { move: () => this.moveFields(form), adjust: () => (this.delivery ? this.deliveryFields(form) : this.adjustFields(form)), waste: () => this.wasteFields(form),
                    use: () => this.useFields(form), checkout: () => this.checkoutFields(form) }[this.kind]
    const submit = build()
    this.initial = {} // what was carried over fills in this form only; the next item starts afresh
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
    const id = await queueChange({ user: this.user, org: this.org, type, payload: { item_id: this.item.id, ...payload }, label })
    this.saved([id], label)
    this.item = null
    this.onSaved?.()
  }

  saved(ids, label) {
    this.lastSaved = { ids, label }
    this.message = [navigator.onLine && this.backOnline ? `Sending: ${label}.` : `Saved on this device: ${label}. It's sent when you're back online.`, true]
  }

  // The places to choose from (Locations::Choices, ADR-075): where it is first, with how much, then this person's recent
  // places, then the rest as a tree. `all`: every place this person may use, not only those with some.
  placeGroups(levels, { all = false } = {}) {
    const totals = perPlace(levels)
    const rank = (id) => this.data.treeOrder?.get(id) ?? Number.MAX_SAFE_INTEGER
    const byTree = (a, b) => rank(a) - rank(b) || (this.paths.get(a) || "").localeCompare(this.paths.get(b) || "")
    const holding = this.places.filter(id => totals.has(id)).sort(byTree)
    if (!all) return [["Where it is", holding]]
    const rest = this.places.filter(id => !totals.has(id))
    const recent = (this.data.person?.recent_place_ids || []).map(Number).filter(id => rest.includes(id))
    return [["Where it is", holding], ["Your recent places", recent], ["Other places", rest.filter(id => !recent.includes(id)).sort(byTree)]].filter(([, ids]) => ids.length)
  }

  placeSelect(levels, value, { all = false, blank = null } = {}) {
    const totals = perPlace(levels)
    const option = (id) => el("option", { value: id, "data-available": String(totals.get(id) || 0) },
      `${this.paths.get(id) || "?"}${totals.has(id) ? ` · ${quantityText(totals.get(id), this.item)}` : ""}`)
    const groups = this.placeGroups(levels, { all })
    const node = el("select", { class: "input", required: true })
    if (blank) node.append(el("option", { value: "" }, blank))
    if (groups.length > 1) for (const [label, ids] of groups) node.append(el("optgroup", { label }, ids.map(option)))
    else for (const id of groups[0]?.[1] || []) node.append(option(id))
    const chosen = value ?? (blank ? null : this.defaultPlace(levels))
    if (chosen !== null && chosen !== undefined && [...node.options].some(o => o.value === String(chosen))) node.value = String(chosen)
    return node
  }

  // Where taking it starts, as online: the latest of this person's places that has some (a technician's van), else where
  // most of it is.
  defaultPlace(levels) {
    const totals = perPlace(levels)
    const recent = (this.data.person?.recent_place_ids || []).map(Number).find(id => totals.has(id))
    if (recent) return recent
    return [...totals.entries()].sort((a, b) => b[1] - a[1])[0]?.[0] ?? null
  }

  lotSelect(levels, placeId, value) {
    const lots = lotsAt(levels, placeId)
    if (!lots.length) return null
    const node = select(lots.map(l => [lotKey(l), lotLabel(l, this.item)]), lots.some(l => String(lotKey(l)) === String(value)) ? value : lotKey(lots[0]))
    lots.forEach((level, index) => {
      node.options[index].dataset.available = String(Number(level.quantity))
      if (level.lot_expires_on && level.lot_expires_on <= today()) node.options[index].dataset.whole = ""
    })
    return node
  }

  // Lot fields that follow the place: re-drawn when it changes.
  lotSlot(levels, placeSelect, { value = null, onChange = null } = {}) {
    const slot = el("div")
    let first = value
    const refresh = () => {
      const lots = this.item.track_lots ? this.lotSelect(levels, placeSelect.value, first) : null
      first = null
      slot.replaceChildren(lots ? field("Lot", lots) : (this.item.track_lots ? el("p", { class: "hint" }, "No lots of it there on this device.") : ""))
      slot.lots = lots
      if (lots && onChange) lots.addEventListener("change", onChange)
      onChange?.()
    }
    placeSelect.addEventListener("change", refresh)
    refresh()
    return slot
  }

  available(levels, placeId, lot) {
    return levels.filter(l => l.location_id === Number(placeId) && (!lot || String(lotKey(l)) === String(lot)))
      .reduce((sum, l) => sum + Number(l.quantity), 0)
  }

  // "Only 4 ea here" under the amount as it's typed, as online (place_stock_controller.js).
  shortHint(quantity, have, skip = () => false) {
    const hint = el("p", { class: "field-error", role: "status", hidden: true })
    const check = () => {
      const wanted = Number(amount(quantity.value))
      const there = have()
      const short = !skip() && Number.isFinite(wanted) && wanted > there
      hint.textContent = short ? (there > 0 ? `Only ${quantityText(there, this.item)} here` : "None here") : ""
      hint.hidden = !short
    }
    quantity.addEventListener("input", check)
    return { hint, check }
  }

  lotPayload(lot) {
    if (!lot) return {}
    return String(lot).startsWith("new:") ? { lot_number: String(lot).slice(4) } : { lot_id: Number(lot) }
  }

  // The shortest end of a place's path no other place on this device shares ("Aisle 01 › Shelf B"), as messages online
  // name it (Locations::Labels#short).
  name(placeId) {
    const names = (this.paths.get(Number(placeId)) || "").split(" › ")
    if (!this.tails) {
      this.tails = new Map()
      for (const path of this.paths.values()) {
        const parts = path.toLowerCase().split(" › ")
        for (let n = 1; n <= parts.length; n++) { const key = parts.slice(-n).join(" › "); this.tails.set(key, (this.tails.get(key) || 0) + 1) }
      }
    }
    for (let n = 1; n < names.length; n++) if (this.tails.get(names.slice(-n).join(" › ").toLowerCase()) === 1) return names.slice(-n).join(" › ")
    return names.join(" › ")
  }

  quantityField(label, quantity, hint, usual = null) {
    const node = field(label, quantity)
    if (hint) node.append(hint.hint)
    if (usual) node.append(usual)
    return node
  }

  // This person's usual amount of the item on Use or on writing off, as online (StockHabits, ADR-080): the device's
  // copy carries those that aren't 1.
  usualAmount(kind) {
    const amounts = this.data.person?.[kind === "waste" ? "usual_waste" : "usual_use"] || {}
    return amounts[String(this.item.id)] || null
  }

  // "Your usual: 2 ea" under the amount, when it started there.
  usualHint(quantity, usual) {
    if (!usual || quantity.value !== usual) return null
    const id = `offline-usual-${Math.random().toString(36).slice(2, 9)}`
    quantity.setAttribute("aria-describedby", [quantity.getAttribute("aria-describedby"), id].filter(Boolean).join(" "))
    return el("p", { id, class: "hint" }, `Your usual: ${quantityText(usual, this.item)}`)
  }

  moveFields(form) {
    const init = this.initial
    const levels = levelsAt(this.data, this.item, this.places)
    if (!levels.length) {
      append(form, el("p", { class: "text-muted" }, "None of it where you can move it from, as far as this device knows."))
      return () => {}
    }
    const from = this.placeSelect(levels, init.location_id)
    const quantity = numberInput(init.quantity || "1")
    let lots
    const short = this.shortHint(quantity, () => this.available(levels, from.value, lots?.lots?.value))
    lots = this.lotSlot(levels, from, { value: init.lot_id, onChange: () => short.check() })
    const destination = [init.to_location_id, this.data.person?.last_destination_id].map(Number).find(id => id && this.places.includes(id) && String(id) !== from.value)
    const to = this.placeSelect(levels, destination ?? null, { all: true, blank: "Choose a location" })
    const noteInput = textInput("Optional", init.note)
    append(form, field("From", from), lots, field("To", to), this.quantityField("Quantity", quantity, short), field("Note", noteInput), this.button("Move", "btn-primary btn-lg w-full", null, "submit"))
    short.check()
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

  adjustFields(form) {
    const init = this.initial
    const levels = levelsAt(this.data, this.item, this.places)
    const changes = [["add", "Added"], ["remove", "Removed"], ["set", "Set to"]]
    const group = el("fieldset", {}, el("legend", { class: "label mb-2" }, "What happened?"))
    const radios = el("div", { class: "grid grid-cols-3 gap-2", role: "radiogroup" })
    const startOn = changes.some(([value]) => value === init.change) ? init.change : "add"
    for (const [value, label] of changes) {
      const input = el("input", { type: "radio", name: "change", value, class: "sr-only" })
      if (value === startOn) input.checked = true
      radios.append(el("label", { class: "flex flex-col items-center gap-1 rounded-xl border border-line py-3 cursor-pointer has-[:checked]:border-accent has-[:checked]:bg-accent-soft has-[:checked]:text-accent-ink has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent" },
        input, el("span", { class: "text-[14px] font-medium" }, label)))
    }
    group.append(radios)
    const place = this.placeSelect(levels, init.location_id, { all: true })
    const lotSlot = el("div")
    const reasonSlot = el("div")
    const quantity = numberInput(init.quantity || "1")
    const noteInput = textInput("Optional", init.note)
    const change = () => form.querySelector("input[name='change']:checked")?.value || "add"
    const short = this.shortHint(quantity, () => this.available(levels, place.value, lotSlot.lots?.value), () => change() !== "remove")
    let reasonWanted = init.reason
    const refresh = () => {
      const lots = this.item.track_lots && change() !== "add" ? this.lotSelect(levels, place.value, init.lot_id) : null
      lotSlot.replaceChildren()
      lotSlot.lots = lots
      lotSlot.newLot = null
      lots?.addEventListener("change", short.check)
      if (this.item.track_lots && change() === "add") {
        const number = textInput("Lot number", init.lot_number)
        const expires = el("input", { type: "date", class: "input", value: init.lot_expires_on || null })
        lotSlot.newLot = { number, expires }
        lotSlot.append(field("Lot number", number), field(this.item.track_expiry ? "Expires" : "Expires (optional)", expires))
      } else if (lots) lotSlot.append(field("Lot", lots))
      const reasons = (this.config.reasons || {})[change()] || []
      const reason = reasons.some(([value]) => value === reasonWanted) ? reasonWanted : reasons[0]?.[0]
      reasonWanted = null
      reasonSlot.replaceChildren(field("Reason", select(reasons, reason, { name: "reason" })))
      noteInput.placeholder = change() === "set" ? "Why it's changing (needed)" : "Optional"
      short.check()
    }
    radios.addEventListener("change", refresh)
    place.addEventListener("change", refresh)
    append(form, group, field("Where", place), lotSlot, this.quantityField("Quantity", quantity, short), reasonSlot, field("Note", noteInput), this.button("Save", "btn-primary btn-lg w-full", null, "submit"))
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
      if (kind === "add" && this.needsExpiry(levels, lotSlot.newLot)) return this.error(form, `Enter when lot ${lotSlot.newLot.number.value.trim()} expires.`)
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

  // A new lot of an item that keeps track of expiry dates needs its date; a lot this device knows has one.
  needsExpiry(levels, newLot) {
    if (!this.item.track_expiry || !newLot || newLot.expires.value) return false
    const number = newLot.number.value.trim().toLowerCase()
    return !(this.data.levelsByItem.get(this.item.id) || []).some(level => String(level.lot_number || "").toLowerCase() === number)
  }

  // "Add what came in" from Delivery arrived (ADR-075): where it went, how many, and the lot and its expiry; always
  // added, as Received.
  deliveryFields(form) {
    const init = this.initial
    const levels = levelsAt(this.data, this.item, this.places)
    const place = this.placeSelect(levels, init.location_id, { all: true })
    const quantity = numberInput(init.quantity || "1")
    const newLot = this.item.track_lots ? { number: textInput("", init.lot_number), expires: el("input", { type: "date", class: "input", value: init.lot_expires_on || null }) } : null
    append(form, field("Where did it go?", place), field(`How many came? (${this.item.unit || "ea"})`, quantity),
      newLot ? el("div", { class: "grid sm:grid-cols-2 gap-4" }, field("Lot number", newLot.number), field(this.item.track_expiry ? "Expires" : "Expires (optional)", newLot.expires)) : null,
      this.button("Save", "btn-primary btn-lg w-full", null, "submit"))
    return () => {
      const q = amount(quantity.value)
      const lot = newLot?.number.value.trim()
      if (!positive(q)) return this.error(form, "Enter how many, like 2 or 2.5.")
      if (newLot && !lot) return this.error(form, "Enter the lot number.")
      if (this.needsExpiry(levels, newLot)) return this.error(form, `Enter when lot ${lot} expires.`)
      const payload = { location_id: Number(place.value), change: "add", reason: "receipt", quantity: q }
      if (newLot) Object.assign(payload, { lot_number: lot, lot_expires_on: newLot.expires.value || null })
      this.save("adjustment.create", payload, `added ${quantityText(q, this.item)} of ${this.item.name}${lot ? `, lot ${lot},` : ""} to ${this.name(place.value)}`)
    }
  }

  wasteFields(form) {
    const init = this.initial
    const levels = levelsAt(this.data, this.item, this.places)
    if (!levels.length) {
      append(form, el("p", { class: "text-muted" }, "None of it where you work, as far as this device knows."))
      return () => {}
    }
    const place = this.placeSelect(levels, init.location_id)
    const usual = this.usualAmount("waste")
    const quantity = numberInput(init.quantity || usual || "1")
    let touched = !!init.quantity
    quantity.addEventListener("input", (event) => { if (event.isTrusted) touched = true })
    let lots
    const short = this.shortHint(quantity, () => this.available(levels, place.value, lots?.lots?.value))
    const reasonChosen = () => form.querySelector("input[name='reason']:checked")?.value
    // A lot past its date, or thrown out because it expired, starts at all of it (as online); another lot at the usual.
    const wholeLot = () => {
      const option = lots?.lots?.selectedOptions[0]
      if (touched || !option) return
      quantity.value = "whole" in option.dataset || reasonChosen() === "expired" ? option.dataset.available : (usual || "1")
      short.check()
    }
    lots = this.lotSlot(levels, place, { value: init.lot_id, onChange: () => { wholeLot(); short.check() } })
    const reasons = el("fieldset", {}, el("legend", { class: "label mb-2" }, this.config.question || "Why?"),
      el("div", { class: "grid grid-cols-2 gap-2" }, (this.config.reasons || []).map(([value, label]) => {
        const input = el("input", { type: "radio", name: "reason", value, class: "sr-only" })
        if (value === init.reason) input.checked = true
        input.addEventListener("change", wholeLot)
        return el("label", { class: "flex items-center gap-2 rounded-xl border border-line px-3 min-h-12 cursor-pointer has-[:checked]:border-accent has-[:checked]:bg-accent-soft has-[:checked]:text-accent-ink has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-accent" },
          input, el("span", { class: "text-[14px] font-medium" }, label))
      })))
    const noteInput = textInput("Optional", init.note)
    const amountField = this.quantityField("Quantity", quantity, short)
    append(form, amountField, reasons, field("From", place), lots, field("Note", noteInput), this.button(this.heading, "btn-primary btn-lg w-full", null, "submit"))
    wholeLot()
    append(amountField, this.usualHint(quantity, usual))
    short.check()
    return () => {
      const lot = lots.lots?.value
      const have = this.available(levels, place.value, lot)
      const reason = reasonChosen()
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
    const init = this.initial
    const levels = levelsAt(this.data, this.item, this.places)
    // Where staff use stock on jobs, the work order or RO number it went on (ADR-064): today's, as online (ADR-075).
    const jobReference = this.config.job_reference ? textInput("Optional: a work order or RO number", init.job_reference ?? todaysJobReference(this.data)) : null
    if (jobReference) jobReference.maxLength = 60
    const place = this.placeSelect(levels, init.location_id, { all: true })
    const usual = this.usualAmount("use")
    const quantity = numberInput(init.quantity || usual || "1")
    const back = el("input", { type: "checkbox", class: "checkbox" })
    back.checked = init.returned === "1"
    let lots
    const short = this.shortHint(quantity, () => this.available(levels, place.value, lots?.lots?.value), () => back.checked)
    lots = this.lotSlot(levels, place, { value: init.lot_id, onChange: () => short.check() })
    const noteInput = textInput("Optional", init.note)
    const placeField = field("From", place)
    const submit = this.button(this.heading, "btn-primary btn-lg w-full", null, "submit")
    // Brought back unused: the form says what Save will do ("Back to where?", "Put back 2 ea").
    const relabel = () => {
      placeField.querySelector("label").textContent = back.checked ? "Back to where?" : "From"
      submit.textContent = back.checked ? `Put back ${[amount(quantity.value) || null, amount(quantity.value) ? this.item.unit : null].filter(Boolean).join(" ")}` : this.heading
      short.check()
    }
    back.addEventListener("change", relabel)
    quantity.addEventListener("input", relabel)
    append(form, this.quantityField("Quantity", quantity, short, this.usualHint(quantity, usual)), placeField, lots,
      el("label", { class: "flex items-center gap-3 min-h-11 text-[14px]" }, back, "Brought back unused"),
      jobReference ? field("Job reference", jobReference) : null, field("Note", noteInput), submit)
    relabel()
    return async () => {
      const lot = lots.lots?.value
      const returning = back.checked
      const have = this.available(levels, place.value, lot)
      if (!positive(quantity.value)) return this.error(form, "Enter how many, like 2 or 2.5.")
      if (!returning && Number(amount(quantity.value)) > have) return this.error(form, `Only ${quantityText(have, this.item)} there, as far as this device knows.`)
      if (this.item.track_lots && !lot) return this.error(form, "Choose which lot.")
      const reference = jobReference?.value.trim().replace(/\s+/g, " ") || null
      // Offered again for the rest of the day, as the server does with the last one used (ADR-075).
      if (jobReference) await new OfflineStore({ user: this.user, org: this.org }).rememberJobReference(reference)
      this.save("adjustment.create", { location_id: Number(place.value), change: returning ? "add" : "remove", reason: returning ? "return" : "usage", quantity: amount(quantity.value),
        job_reference: reference, note: noteInput.value.trim() || null, ...this.lotPayload(lot) },
        `${returning ? "brought back" : "used"} ${quantityText(amount(quantity.value), this.item)} of ${this.item.name}${reference ? ` (${reference})` : ""}`)
    }
  }

  // Lending something out (CheckoutsController, ADR-053): to whom, from where, until when.
  checkoutFields(form) {
    const init = this.initial
    const levels = levelsAt(this.data, this.item, this.places)
    if (!levels.length) {
      append(form, el("p", { class: "text-muted" }, "None of it where you can lend it from, as far as this device knows."))
      return () => {}
    }
    const holders = this.config.holders || []
    const who = select([["", "Choose who"], ...holders, ["new", "Someone new"]], init.holder || "", { required: false })
    const newName = textInput("Their name", init.new_person_name)
    const newSlot = el("div", { hidden: who.value !== "new" }, field("Name", newName))
    // Who borrows it most, one tap each, and a word when you choose yourself, as online (ADR-080).
    const usual = ((this.config.usual_holders || {})[String(this.item.id)] || []).map(key => holders.find(([value]) => value === key)).filter(Boolean)
    const youId = `offline-you-${Math.random().toString(36).slice(2, 9)}`
    const you = el("p", { id: youId, class: "text-[13px] text-warning mt-1", role: "status", hidden: true }, "That's you. If someone else is taking it, choose them instead.")
    who.setAttribute("aria-describedby", youId)
    const choices = usual.map(([value, label]) => {
      const choice = el("button", { type: "button", class: "btn-outline btn-sm max-w-full aria-pressed:bg-accent-soft aria-pressed:text-accent aria-pressed:border-accent", "aria-pressed": "false", "data-key": value },
        el("span", { class: "truncate" }, label.replace(/ \(team\)$/, "")))
      choice.addEventListener("click", () => { who.value = value; who.dispatchEvent(new Event("change")) })
      return choice
    })
    const marked = () => {
      newSlot.hidden = who.value !== "new"
      for (const choice of choices) choice.setAttribute("aria-pressed", String(choice.dataset.key === who.value))
      you.hidden = !this.config.me || who.value !== this.config.me
    }
    who.addEventListener("change", marked)
    const usualLabel = `offline-usual-holders-${Math.random().toString(36).slice(2, 9)}`
    const usualRow = choices.length ? el("div", { class: "flex flex-wrap items-center gap-2 mb-2", role: "group", "aria-labelledby": usualLabel },
      el("span", { id: usualLabel, class: "text-[13px] text-muted" }, "Usually"), ...choices) : null
    const place = this.placeSelect(levels, init.location_id)
    const quantity = numberInput(init.quantity || "1")
    let lots
    const short = this.shortHint(quantity, () => this.available(levels, place.value, lots?.lots?.value))
    lots = this.lotSlot(levels, place, { value: init.lot_id, onChange: () => short.check() })
    const due = el("input", { type: "date", class: "input", value: this.config.due_on || "" })
    const condition = textInput("Optional")
    const noteInput = textInput("Optional", init.note)
    const whoField = field("Who's taking it", who)
    if (usualRow) whoField.insertBefore(usualRow, who)
    whoField.append(you)
    marked()
    append(form, whoField, newSlot, field("From", place), lots, this.quantityField("Quantity", quantity, short),
      field("Due back", due), field("Condition", condition), field("Note", noteInput), this.button("Check out", "btn-primary btn-lg w-full", null, "submit"))
    short.check()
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
    const ids = []
    for (const need of needs) {
      ids.push(await queueChange({ user: this.user, org: this.org, type: "transfer.create", label: `moved ${quantityText(need.quantity, need.item)} of ${need.item.name} to ${this.name(this.placeId)}`,
        payload: { item_id: need.item.id, from_location_id: need.source.location_id, to_location_id: Number(this.placeId), quantity: String(need.quantity), ...this.lotPayload(need.source.lot_id || (need.source.lot_number && `new:${need.source.lot_number}`)) } }))
      moved.push(`${quantityText(need.quantity, need.item)} ${need.item.name}`)
    }
    this.saved(ids, `moved ${moved.join(", ")} to ${this.name(this.placeId)}`)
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
