// Durable queue of mutations that must reach the server exactly once.
//
// Every operation carries a client-generated UUID that the server uses as an
// idempotency key, so replaying after a timeout, a crash or a reconnect is
// always safe. Data is namespaced per user AND organization so one person's
// queued work can never be sent under another account or tenant, and it is
// wiped on sign-out (see clearAll).
import { connect } from "lib/idb"

const DB_PREFIX = "magpie-outbox"
const STORE = "operations"

function open(namespace) {
  return connect(`${DB_PREFIX}:${namespace}`, 1, (db) => {
    const store = db.createObjectStore(STORE, { keyPath: "id" })
    store.createIndex("createdAt", "createdAt")
  })
}

function tx(db, mode, fn) {
  return new Promise((resolve, reject) => {
    const transaction = db.transaction(STORE, mode)
    const result = fn(transaction.objectStore(STORE))
    transaction.oncomplete = () => resolve(result?.result ?? result)
    transaction.onerror = () => reject(transaction.error)
  })
}

export class Outbox {
  constructor(namespace) {
    this.namespace = namespace
    this.connection = open(namespace)
    this.memory = new Map() // fallback when IndexedDB is unavailable (private mode)
  }

  // The open database (opened again after another page deleted or upgraded it, lib/idb), or null.
  get ready() { return this.connection() }

  async put(op) {
    const db = await this.ready
    const record = { status: "pending", attempts: 0, createdAt: Date.now(), ...op }
    if (!db) { this.memory.set(record.id, record); return record }
    await tx(db, "readwrite", store => store.put(record))
    return record
  }

  async update(id, changes) {
    const db = await this.ready
    if (!db) { const r = this.memory.get(id); if (r) this.memory.set(id, { ...r, ...changes }); return }
    const existing = await tx(db, "readonly", store => store.get(id))
    if (existing) await tx(db, "readwrite", store => store.put({ ...existing, ...changes }))
  }

  async remove(id) {
    const db = await this.ready
    if (!db) { this.memory.delete(id); return }
    await tx(db, "readwrite", store => store.delete(id))
  }

  async all() {
    const db = await this.ready
    if (!db) return [...this.memory.values()].sort((a, b) => a.createdAt - b.createdAt)
    const rows = await tx(db, "readonly", store => store.getAll())
    return (rows || []).sort((a, b) => a.createdAt - b.createdAt)
  }

  async pending() { return (await this.all()).filter(op => op.status === "pending") }

  // Sends pending operations in order. Network failures stop the run and leave
  // the operation queued; server rejections (409/422/403) are kept as
  // conflicts for the person to see — never silently dropped.
  async flush(send, onChange = () => {}) {
    if (this.flushing) return this.flushing
    this.flushing = (async () => {
      // Keep going until the queue is empty: operations added while a flush is
      // running are picked up in the next pass instead of waiting for a timer.
      let stalled = false
      for (let pass = 0; pass < 50 && !stalled; pass++) {
        const batch = await this.pending()
        if (batch.length === 0) break
        for (const op of batch) {
        let response
        try {
          response = await send(op)
        } catch {
          await this.update(op.id, { attempts: op.attempts + 1, lastError: "offline" })
          onChange(op, "waiting")
          stalled = true
          break
        }
        if (response.ok) {
          await this.remove(op.id)
          onChange(op, "synced", response.data)
        } else if ([400, 403, 404, 409, 422].includes(response.status)) {
          await this.update(op.id, { status: "conflict", lastError: response.data?.message || `Error ${response.status}` })
          onChange(op, "conflict", response.data)
        } else {
          await this.update(op.id, { attempts: op.attempts + 1, lastError: `Error ${response.status}` })
          onChange(op, "waiting")
          stalled = true
          break
        }
        }
      }
    })().finally(() => { this.flushing = null })
    return this.flushing
  }
}

// Removes what's kept offline on this device: the outbox, count snapshots (magpie-kv) and the items, places and stock
// (magpie-store). Signing out removes everyone's. An account switch passes keep, the signed-in person's id: their own
// databases (named "<prefix>:<user>:<organization>") stay, since the page that just opened may already have queued a
// count in them, and deleting it would lose that count with nothing left to send.
export async function clearAll({ keep = null } = {}) {
  if (!indexedDB.databases) return
  const databases = await indexedDB.databases()
  const prefixes = [DB_PREFIX, "magpie-kv", "magpie-store"]
  const offline = (name) => prefixes.some(prefix => name?.startsWith(`${prefix}:`))
  const theirOwn = (name) => keep && prefixes.some(prefix => name.startsWith(`${prefix}:${keep}:`))
  await Promise.all(databases.filter(d => offline(d.name) && !theirOwn(d.name)).map(d => new Promise(resolve => {
    const request = indexedDB.deleteDatabase(d.name)
    request.onsuccess = request.onerror = request.onblocked = () => resolve()
  })))
}
