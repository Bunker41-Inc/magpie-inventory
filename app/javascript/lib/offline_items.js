// The items list and an item's page with no connection, drawn from what the device keeps (lib/offline_store.js,
// ADR-048). Drawn like items/_row and items/show, with what the device has: no photos, history or approvals.
import { el, quantityText, emptyState } from "lib/offline_count"
import { lookupCandidates } from "lib/barcode_lookup"
import { onHand, stockState } from "lib/offline_store"
import { itemKey } from "lib/offline_changes"

// An item's page, or its edit page. One added on this device has no id yet: its page is drawn from the one kept for
// every item (/items/0) with the device's id for it (ADR-050).
export function itemPath(itemsUrl, item, suffix = "") {
  return String(item.id).startsWith("new:") ? `${itemsUrl}/0${suffix}?pending=${encodeURIComponent(item.id)}` : `${itemsUrl}/${item.id}${suffix}`
}

export function itemFromAddress(data, id, params) {
  return data.itemsById.get(id === "0" && params.get("pending") ? params.get("pending") : itemKey(id))
}

function waiting(item) {
  return item.pending || item.edited ? el("span", { class: "badge-accent" }, "Waiting to send") : null
}

const PER_PAGE = 100
const native = () => document.body.classList.contains("native")

function badge(state) {
  if (state === "out") return el("span", { class: "badge-danger" }, "Out of stock")
  if (state === "low") return el("span", { class: "badge-warning" }, "Low stock")
  if (state === "not_stocked") return el("span", { class: "badge-neutral" }, "Out, not stocked")
  return null
}

function note(text) {
  return el("p", { class: "mb-3 text-[14px] text-muted", role: "status" }, text)
}

// As Items::Search matches: every word in the name, SKU, code, or the other numbers and custom field text the server
// sends (search_text), or a barcode.
function matches(item, q) {
  const text = [item.name, item.sku, item.code, item.number && `#${item.number}`, item.search_text].filter(Boolean).join(" ").toLowerCase()
  const squashed = text.replace(/[^\p{L}\p{N}]+/gu, "") // "lf11355" finds LF-11355
  const words = q.toLowerCase().match(/[\p{L}\p{N}]+/gu) || []
  if (words.length && words.every(word => text.includes(word) || squashed.includes(word))) return true
  const candidates = new Set(lookupCandidates(q))
  return (item.barcodes || []).some(barcode => lookupCandidates(barcode).some(c => candidates.has(c)))
}

// A category and the categories inside it.
function categoryTree(categories, id) {
  const ids = new Set([Number(id)])
  let grew = true
  while (grew) {
    grew = false
    for (const category of categories.values()) if (!ids.has(category.id) && ids.has(category.parent_id)) { ids.add(category.id); grew = true }
  }
  return ids
}

// The items list (ItemsController#index): search, category, place and stock filters, a page of 100 at a time.
export function drawItems(container, data, { params, itemsUrl, icon }) {
  const q = (params.get("q") || "").trim()
  const category = params.get("category")
  const location = params.get("location")
  const stock = params.get("stock")
  let items = data.items
  if (category) { const ids = categoryTree(data.categories, category); items = items.filter(i => ids.has(i.category_id)) }
  if (location) {
    const here = (level) => { const l = data.locationsById.get(level.location_id); return l && (l.id === Number(location) || (l.ancestor_ids || []).includes(Number(location))) }
    items = items.filter(i => (data.levelsByItem.get(i.id) || []).some(here))
  }
  if (q) items = items.filter(i => matches(i, q))
  const rows = items.map(item => ({ item, quantity: onHand(data, item) }))
  const shown = stock ? rows.filter(({ item, quantity }) => {
    const state = stockState(item, quantity)
    switch (stock) {
      case "in": return quantity > 0
      case "out": return state === "out"
      case "low": return state === "low"
      case "at_risk": return state === "out" || state === "low"
      case "healthy": return quantity > 0 && state === null && item.min_quantity !== null
      case "not_stocked": return state === "not_stocked"
      case "no_min": return item.min_quantity === null && quantity > 0
      default: return true
    }
  }) : rows

  const filtered = q || category || location || stock
  if (shown.length === 0) {
    container.replaceChildren(filtered
      ? emptyState("No matching items", "Try a different search or clear the filters. Only what's kept on this device can be searched offline.")
      : emptyState("No items on this device yet", "I keep them here the next time Magpie opens with a connection.", { magpie: true }))
    return
  }
  const list = el("div", { class: "divide-line" })
  container.replaceChildren(
    note(`No connection: ${shown.length.toLocaleString()} ${shown.length === 1 ? "item" : "items"} kept on this device.`),
    el("div", { class: "card overflow-hidden" }, list))
  const more = (from) => {
    for (const { item, quantity } of shown.slice(from, from + PER_PAGE)) {
      const categoryName = data.categories.get(item.category_id)?.name
      list.append(el("a", { href: itemPath(itemsUrl, item), class: "row-link" },
        el("span", { class: "size-12 rounded-lg bg-fill text-faint flex items-center justify-center shrink-0", "aria-hidden": "true" }, icon(item.item_type === "equipment" ? "wrench" : "package")),
        el("span", { class: "flex-1 min-w-0" },
          el("span", { class: "block font-medium line-clamp-2 break-words" }, item.name),
          el("span", { class: "block text-[13px] text-muted truncate" }, [categoryName, item.sku].filter(Boolean).join(" · ") || (item.number ? `Item #${item.number}` : "")),
          waiting(item)),
        el("span", { class: "text-right shrink-0" },
          el("span", { class: "block font-semibold tabular-nums" }, quantityText(quantity, item)),
          badge(stockState(item, quantity)))))
    }
    container.querySelector("[data-role='more']")?.remove()
    const left = shown.length - from - PER_PAGE
    if (left <= 0) return
    const button = el("button", { type: "button", class: "btn-outline btn-sm" }, `Show ${Math.min(left, PER_PAGE)} more (${left.toLocaleString()} left)`)
    button.addEventListener("click", () => more(from + PER_PAGE))
    container.append(el("div", { class: "mt-4 flex justify-center", "data-role": "more" }, button))
  }
  more(0)
}

// An item's page (ItemsController#show): on hand, where it is, and its details.
export function drawItem(container, data, { id, itemsUrl, icon, params, manage }) {
  const item = itemFromAddress(data, id, params)
  const back = native() ? null : el("a", { href: itemsUrl, class: "inline-flex items-center gap-1 text-[14px] text-accent-ink mb-2 -ml-1 hover:underline" }, icon("chevron-left", "size-4"), "Items")
  if (!item) {
    container.replaceChildren(el("header", { class: "mb-5 lg:mb-7" }, back),
      emptyState("This item isn't on this device", "Items kept for offline use are the ones stocked where you work. Open it again with a connection."))
    return
  }
  document.title = item.name
  const quantity = onHand(data, item)
  const levels = (data.levelsByItem.get(item.id) || [])
    .map(level => ({ level, path: data.paths.get(level.location_id) || "" }))
    .sort((a, b) => a.path.localeCompare(b.path) || String(a.level.lot_number || "").localeCompare(String(b.level.lot_number || "")))

  const header = el("header", { class: "mb-5 lg:mb-7" }, back,
    el("div", { class: "flex flex-wrap items-end justify-between gap-3" },
      el("div", { class: "min-w-0" },
        el("h1", { class: `text-[26px] sm:text-[30px] font-bold leading-tight tracking-tight break-words${native() ? " native-sr-only" : ""}` }, item.name),
        waiting(item)),
      manage ? el("a", { href: itemPath(itemsUrl, item, "/edit"), class: "btn-outline" }, "Edit") : null))
  const onHandCard = el("section", { class: "card card-pad" },
    el("p", { class: "text-[13px] font-medium text-muted" }, "On hand"),
    el("p", { class: "mt-1 flex flex-wrap items-baseline gap-x-2 gap-y-1" },
      el("span", { class: "text-[40px] font-semibold tracking-tight tabular-nums leading-none" }, quantityText(quantity, item, { unit: false })),
      el("span", { class: "text-muted" }, item.unit),
      badge(stockState(item, quantity))),
    item.min_quantity !== null && item.min_quantity !== undefined
      ? el("p", { class: "mt-1 text-[14px] text-muted" }, `Minimum ${quantityText(item.min_quantity, item)}${item.reorder_quantity ? ` · reorder ${quantityText(item.reorder_quantity, item)}` : ""}`)
      : null)
  const where = el("section", { class: "card overflow-hidden", "aria-labelledby": "where" },
    el("h2", { id: "where", class: "font-semibold px-4 sm:px-5 pt-4 pb-2" }, "Where it is"),
    levels.length
      ? el("div", { class: "divide-line" }, levels.map(({ level, path }) => el("div", { class: "row" },
          el("span", { class: "text-muted" }, icon("map-pin")),
          el("span", { class: "flex-1 min-w-0" },
            el("span", { class: "block font-medium break-words" }, path),
            level.lot_number ? el("span", { class: "block text-[13px] text-muted" }, `Lot ${level.lot_number}`) : null),
          el("span", { class: "font-semibold tabular-nums" }, quantityText(level.quantity, item)))))
      : el("p", { class: "px-4 sm:px-5 pb-4 text-muted" }, "None in stock where you work."))
  const facts = [
    ["SKU", item.sku], ["Code", item.code], ["Barcodes", (item.barcodes || []).join(", ")],
    ["Category", data.categories.get(item.category_id)?.name], ["Unit", item.unit],
    ["Packs", (item.packs || []).map(p => `${p.name} (${quantityText(p.quantity, item)})`).join(", ")]
  ].filter(([, value]) => value)
  const details = el("section", { class: "card card-pad", "aria-labelledby": "details" },
    el("h2", { id: "details", class: "font-semibold mb-2" }, "Details"),
    el("dl", { class: "grid grid-cols-[auto_1fr] gap-x-4 gap-y-1.5 text-[14px]" },
      facts.flatMap(([label, value]) => [el("dt", { class: "text-muted" }, label), el("dd", { class: "min-w-0 break-words" }, value)])))

  container.replaceChildren(header,
    note("No connection: this is what's kept on this device. Photos, history and the rest come back with the connection."),
    el("div", { class: "space-y-6 max-w-3xl" }, onHandCard, where, details))
}
