// What this device keeps to work with no connection (ADR-048): the items, places, categories, stock and places' minimums
// its person works with, from /o/<org>/offline/catalog (Offline::Catalog), a page at a time and then only what
// changed. Namespaced per person and organization, like the outbox, and wiped on sign-out (lib/pwa.js). What it shows
// as on hand includes the changes made here that are still waiting to be sent (lib/offline_changes.js).
import { changesOutbox, applyPending, applyPendingItems } from "lib/offline_changes"
import { connect } from "lib/idb"

const STORES = ["items", "levels", "locations", "categories", "minimums", "meta"]

function open(namespace) {
  return connect(`magpie-store:${namespace}`, 4, (db, event) => {
    if (event.oldVersion < 1) {
      for (const name of ["items", "locations"]) db.createObjectStore(name, { keyPath: "id" })
      const levels = db.createObjectStore("levels", { keyPath: "id" })
      levels.createIndex("item_id", "item_id")
      levels.createIndex("location_id", "location_id")
      db.createObjectStore("meta")
    }
    // Version 2: places' minimums, for restocking offline (ADR-049). Synced from the start of that kind.
    if (event.oldVersion < 2) db.createObjectStore("minimums", { keyPath: "id" })
    // Version 3: the folders store (versions 1 and 2) became categories (ADR-066), and items carry category_id, so
    // everything is fetched again.
    if (event.oldVersion < 3) {
      if (db.objectStoreNames.contains("folders")) db.deleteObjectStore("folders")
      db.createObjectStore("categories", { keyPath: "id" })
    }
    // Version 4: items carry the other numbers they're found by (search_text: part numbers, custom fields, ADR-073), so
    // everything is fetched again.
    if (event.oldVersion < 4) for (const name of STORES) event.target.transaction.objectStore(name).clear()
  })
}

const done = (transaction) => new Promise((resolve, reject) => {
  transaction.oncomplete = () => resolve()
  transaction.onerror = transaction.onabort = () => reject(transaction.error)
})
const result = (request) => new Promise((resolve, reject) => {
  request.onsuccess = () => resolve(request.result)
  request.onerror = () => reject(request.error)
})

const syncing = new Map() // one sync at a time per namespace in this tab

export class OfflineStore {
  constructor({ user, org, url }) {
    this.user = user
    this.org = org
    this.namespace = `${user}:${org}`
    this.url = url
    this.connection = open(this.namespace)
  }

  // The open database (opened again after another page deleted or upgraded it, lib/idb), or null.
  get ready() { return this.connection() }

  // Brings the device up to date, a page at a time. Throws if the server can't be reached.
  sync() {
    if (syncing.has(this.namespace)) return syncing.get(this.namespace)
    const run = this.#sync().finally(() => syncing.delete(this.namespace))
    syncing.set(this.namespace, run)
    return run
  }

  async #sync() {
    const db = await this.ready
    if (!db || !this.url) return false
    let cursor = await this.meta("cursor")
    for (let page = 0; page < 500; page++) {
      const url = new URL(this.url, window.location.href)
      if (cursor) url.searchParams.set("cursor", cursor)
      const response = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return false
      const data = await response.json()
      await this.#apply(db, data)
      cursor = data.cursor
      if (!data.more) break
    }
    this.cache = null
    return true
  }

  async #apply(db, data) {
    const transaction = db.transaction(STORES, "readwrite")
    const store = (name) => transaction.objectStore(name)
    if (data.reset) for (const name of STORES) store(name).clear()
    for (const item of data.items) store("items").put(item)
    for (const location of data.locations) store("locations").put(location)
    for (const category of data.categories) store("categories").put(category)
    for (const minimum of data.minimums || []) store("minimums").put(minimum)
    // Nothing left at a place: forget it rather than keep a zero.
    for (const level of data.levels) Number(level.quantity) === 0 ? store("levels").delete(level.id) : store("levels").put(level)
    for (const { type, id } of data.tombstones) {
      if (type === "Category") { store("categories").delete(id); continue }
      if (type === "ReorderLevel") { store("minimums").delete(id); continue }
      const [name, index] = type === "Item" ? ["items", "item_id"] : ["locations", "location_id"]
      store(name).delete(id)
      const keys = await result(store("levels").index(index).getAllKeys(id))
      for (const key of keys) store("levels").delete(key)
    }
    store("meta").put(data.cursor, "cursor")
    store("meta").put(Date.now(), "synced_at")
    await done(transaction)
  }

  async meta(key) {
    const db = await this.ready
    return db ? result(db.transaction("meta").objectStore("meta").get(key)) : null
  }

  // Everything, read once and kept for this page: lists and searches run over it in memory.
  async all() {
    if (this.cache) return this.cache
    const db = await this.ready
    if (!db) return null
    const transaction = db.transaction(STORES)
    const read = (name) => result(transaction.objectStore(name).getAll())
    const [storedItems, storedLevels, locations, categories, minimums, syncedAt] = await Promise.all([
      read("items"), read("levels"), read("locations"), read("categories"), read("minimums"), result(transaction.objectStore("meta").get("synced_at"))
    ])
    if (!syncedAt) return null // never synced: nothing to show
    const pending = this.user ? await changesOutbox(this.user, this.org).pending() : []
    const levels = applyPending(storedLevels, pending)
    const items = applyPendingItems(storedItems, pending)
    const levelsByItem = new Map()
    for (const level of levels) (levelsByItem.get(level.item_id) || levelsByItem.set(level.item_id, []).get(level.item_id)).push(level)
    const locationsById = new Map(locations.map(l => [l.id, l]))
    const paths = new Map(locations.map(l => [l.id, [...(l.ancestor_ids || []), l.id].map(id => locationsById.get(id)?.name).filter(Boolean).join(" › ")]))
    this.cache = {
      items: items.sort((a, b) => a.name.localeCompare(b.name)),
      itemsById: new Map(items.map(i => [i.id, i])),
      levelsByItem, locationsById, paths,
      categories: new Map(categories.map(c => [c.id, c])),
      minimums,
      syncedAt
    }
    return this.cache
  }
}

// On hand at the places this device knows (all of them for someone not limited to some).
export function onHand(data, item) {
  return (data.levelsByItem.get(item.id) || []).reduce((sum, level) => sum + Number(level.quantity), 0)
}

// Item#stock_state: out at zero or less (out, not stocked without a minimum: not at risk, ADR-074), low at or under
// its minimum. What's on order isn't kept on the device, so offline an item on order still reads low or out.
export function stockState(item, quantity) {
  const hasMinimum = item.min_quantity !== null && item.min_quantity !== undefined
  if (quantity <= 0) return hasMinimum ? "out" : "not_stocked"
  if (hasMinimum && quantity <= Number(item.min_quantity)) return "low"
  return null
}
