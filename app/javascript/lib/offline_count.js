// The counting screen with no connection: whichever tab, place or search was
// asked for, drawn from the count's lines kept on the device (the snapshot, see
// StockCountsController#snapshot), with the entries still waiting to be sent on
// top. Lines are drawn as stock_counts/_line.html.erb draws them, so counting on
// them works the same way (count_session_controller.js).
import { lookupCandidates } from "lib/barcode_lookup"

export const PER_PAGE = 100

// A pack's barcode counts the whole pack (ADR-026); the server works it out the same way.
export function packMultiplier(code, line) {
  const scanned = new Set(lookupCandidates(code))
  for (const pack of line.packs || []) {
    for (const barcode of pack.barcodes || []) {
      if (lookupCandidates(barcode).some(c => scanned.has(c))) return parseFloat(pack.quantity) || 1
    }
  }
  return 1
}

// The lines as this device knows them: the snapshot, then each entry not sent yet, in order.
export function currentLines(lines, pending) {
  const byId = new Map(lines.map(line => [String(line.id), { ...line }]))
  for (const op of pending) {
    const body = op.body || {}
    const line = body.line_id && byId.get(String(body.line_id))
    const quantity = parseFloat(body.quantity)
    if (!line || !Number.isFinite(quantity)) continue
    const before = parseFloat(line.counted_quantity) || 0
    const after = body.mode === "set" ? quantity : before + quantity * (body.code ? packMultiplier(body.code, line) : 1)
    line.counted_quantity = String(Math.max(0, after))
    line.status = "counted"
  }
  return [...byId.values()]
}

// The view's lines, in the server's order: what's left to count first, each place's shelves in the order they were
// set up (the walk), then by name.
export function linesFor(lines, { filter, q, locationId }) {
  let shown = lines
  if (locationId) shown = shown.filter(line => String(line.location_id) === String(locationId) || (line.location_ancestor_ids || []).some(id => String(id) === String(locationId)))
  if (q) shown = shown.filter(line => matches(line, q))
  if (filter === "todo") shown = shown.filter(line => line.status !== "counted")
  if (filter === "counted") shown = shown.filter(line => line.status === "counted")
  return [...shown].sort(compare)
}

// As the count's search online (Item.search): every word typed starts a word of the item's name or SKU ("wash 104"
// finds Washer 104, "lf11355" finds LF-11355), or what was typed is part of the name or SKU, or it's the item's label
// code or a barcode, whole. Never part of a label code: those are random, so "104" would find whichever codes hold it.
function matches(line, q) {
  const own = [line.item_name, line.sku].filter(Boolean).join(" ").toLowerCase()
  const typed = q.toLowerCase()
  const itemWords = searchWords(own)
  const starts = word => itemWords.some(itemWord => itemWord.startsWith(word))
  const words = typed.match(/[\p{L}\p{N}]+/gu) || []
  if (words.length && words.every(word => starts(word) || (splitRun(word).length > 1 && splitRun(word).every(starts)))) return true
  if (typed.length >= 3 && own.includes(typed)) return true
  const candidates = new Set(lookupCandidates(q))
  return [line.item_code, ...(line.barcodes || [])].some(code => code && lookupCandidates(code).some(c => candidates.has(c)))
}

// An item's words as the server splits them (magpie_search_words): runs of letters and digits, and each run again where
// letters meet digits, so "OF200" is of200, of and 200.
function searchWords(text) {
  return (text.match(/[\p{L}\p{N}]+/gu) || []).flatMap(run => [run, ...splitRun(run)])
}

function splitRun(word) { return word.match(/\p{L}+|\p{N}+/gu) || [] }

// One item at a time (count-session's tally): every line at the place, in the walk's order, counted or not, so each
// keeps its place as it's counted.
export function walkOrder(lines, locationId) {
  const here = locationId ? lines.filter(line => String(line.location_id) === String(locationId) || (line.location_ancestor_ids || []).some(id => String(id) === String(locationId))) : lines
  return [...here].sort(compareWalk)
}

function compare(a, b) {
  const counted = (a.status === "counted") - (b.status === "counted")
  return counted || compareWalk(a, b)
}

function compareWalk(a, b) {
  const walkA = [...(a.location_ancestor_ids || []), a.location_id]
  const walkB = [...(b.location_ancestor_ids || []), b.location_id]
  for (let i = 0; i < Math.min(walkA.length, walkB.length); i++) if (walkA[i] !== walkB[i]) return walkA[i] - walkB[i]
  if (walkA.length !== walkB.length) return walkA.length - walkB.length
  return String(a.item_name).localeCompare(String(b.item_name))
}

// Quantity.format: up to the unit's decimal places, with thousands separators.
export function quantityText(value, line, { unit = true } = {}) {
  const number = Number(value)
  if (value === null || value === undefined || !Number.isFinite(number)) return "—"
  const text = number.toLocaleString("en-US", { maximumFractionDigits: line.decimal_places ?? 4 })
  return unit && line.unit ? `${text} ${line.unit}` : text
}

function el(tag, attributes = {}, ...children) {
  const node = document.createElement(tag)
  for (const [name, value] of Object.entries(attributes)) {
    if (value === null || value === undefined || value === false) continue
    node.setAttribute(name, value === true ? "" : String(value))
  }
  node.append(...children.flat().filter(child => child !== null && child !== undefined && child !== false))
  return node
}

// One line, as stock_counts/_line.html.erb draws it while counting. `where` is the line's place as the page names it
// (shorter when counting at a place), `icon(name)` an icon from the page.
export function lineRow(line, { blind, where, icon }) {
  const place = String(line.location_path || "").split(" › ").at(-1)
  const name = line.item_name
  const details = el("p", { class: "text-[13px] text-muted break-words" },
    where,
    line.lot_number ? ` · lot ${line.lot_number}` : null,
    line.added ? " · found during count" : null)
  if (!blind && line.expected_quantity !== undefined && line.expected_quantity !== null) {
    details.append(" · expected ", el("span", { class: "tabular-nums" }, quantityText(line.expected_quantity, line)), " at start")
  }
  if (line.status === "recount") details.append(" · ", el("span", { class: "text-warning font-medium" }, "recount"))

  const middle = el("div", { class: "flex-1 min-w-0 basis-40" }, el("p", { class: "font-medium line-clamp-2 break-words" }, name), details)
  if (line.track_lots) {
    middle.append(el("button", { type: "button", class: "text-[13px] link mt-0.5", "data-action": "count-session#anotherLot",
      "data-item-id": line.item_id, "data-item-name": name, "data-location-id": line.location_id, "data-location-name": where }, "Another lot here"))
  }
  if ((line.packs || []).length && !line.serialized) middle.append(packsPanel(line, place))

  const quantity = line.counted_quantity === null || line.counted_quantity === undefined ? "" : quantityText(line.counted_quantity, line, { unit: false }).replace(/,/g, "")
  const input = el("input", { type: "text", inputmode: "decimal", autocomplete: "off", value: quantity, placeholder: "–",
    class: "input h-11 w-20 text-center text-lg font-semibold tabular-nums", "aria-label": `Counted quantity of ${name} at ${place}`,
    "data-count-session-target": "input",
    "data-action": "keydown.enter->count-session#commitAndNext input->count-session#commitSoon change->count-session#commit focus->count-session#select" })
  const controls = el("div", { class: "flex items-center gap-1.5 ml-auto" },
    el("button", { type: "button", class: "btn-secondary w-11 h-11 px-0 shrink-0", "data-action": "count-session#decrement", "aria-label": `One less ${name}` }, icon("minus")),
    input,
    el("button", { type: "button", class: "btn-secondary w-11 h-11 px-0 shrink-0", "data-action": "count-session#increment", "aria-label": `One more ${name}` }, icon("plus")),
    el("span", { class: "w-6 flex justify-center", "data-role": "state" }))

  return el("div", { id: `stock_count_line_${line.id}`, class: "row flex-wrap sm:flex-nowrap", "data-count-session-target": "row",
      "data-line-id": line.id, "data-item-id": line.item_id, "data-location-id": line.location_id, "data-status": line.status, "data-offline-row": true },
    el("span", { class: "size-11 rounded-lg bg-fill text-faint flex items-center justify-center shrink-0", "aria-hidden": "true" }, icon(line.equipment ? "wrench" : "package")),
    middle, controls)
}

function packsPanel(line, place) {
  const field = (label, ariaLabel, packId, packQuantity) => el("label", { class: "block" },
    el("span", { class: "block text-[13px] text-muted" }, label),
    el("input", { type: "text", inputmode: "decimal", autocomplete: "off", class: "input h-10 w-20 tabular-nums", "data-pack-id": packId,
      "data-pack-quantity": packQuantity, "data-action": "input->count-session#packTotal keydown.enter->count-session#commitPacks", "aria-label": ariaLabel }))
  return el("details", { class: "mt-1" },
    el("summary", { class: "text-[13px] link cursor-pointer w-fit" }, "Count in packs"),
    el("div", { class: "mt-2 flex flex-wrap items-end gap-2", "data-role": "packs", "data-unit": line.unit },
      line.packs.map(pack => field(pack.label, `${pack.label}, ${line.item_name} at ${place}`, pack.id, pack.quantity)),
      field(`Loose (${line.unit})`, `Loose (${line.unit}), ${line.item_name} at ${place}`, "each", "1"),
      el("button", { type: "button", class: "btn-secondary h-10", "data-action": "count-session#commitPacks" }, "Set count"),
      el("span", { class: "text-[13px] text-muted tabular-nums", "data-role": "pack-total", "aria-live": "polite" })))
}

// The magpie's mark, borrowed from the offline banner (shared/_offline_banner), which every page has: drawn on the
// device, a screen gets the same bird without a second copy of the artwork.
export function magpieMark(className = "size-10") {
  const svg = document.querySelector("#offline-banner [data-magpie-mark] svg")?.cloneNode(true)
  if (svg) svg.setAttribute("class", className)
  return svg || null
}

// shared/_empty_state.html.erb: without its icon, or with the magpie (`magpie: true`).
export function emptyState(title, body, { magpie = false } = {}) {
  const mark = magpie ? magpieMark() : null
  return el("div", { class: "card card-pad text-center py-12 px-6" },
    mark ? el("div", { class: "mx-auto mb-4 size-16 rounded-full bg-surface ring-1 ring-line shadow-card flex items-center justify-center", "aria-hidden": "true" }, mark) : null,
    el("h2", { class: "text-lg font-semibold" }, title),
    el("p", { class: "mt-1.5 text-muted max-w-sm mx-auto" }, body))
}

export { el }
