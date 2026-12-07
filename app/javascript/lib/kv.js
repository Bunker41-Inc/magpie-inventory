// Tiny IndexedDB key-value store, namespaced per user + organization.
import { connect } from "lib/idb"

export class KV {
  constructor(namespace) {
    this.connection = connect(`magpie-kv:${namespace}`, 1, (db) => db.createObjectStore("kv"))
  }

  // The open database (opened again after another page deleted or upgraded it, lib/idb), or null.
  get ready() { return this.connection() }

  async get(key) {
    const db = await this.ready
    if (!db) return null
    return new Promise(resolve => {
      const req = db.transaction("kv").objectStore("kv").get(key)
      req.onsuccess = () => resolve(req.result ?? null)
      req.onerror = () => resolve(null)
    })
  }

  async set(key, value) {
    const db = await this.ready
    if (!db) return
    return new Promise(resolve => {
      const tx = db.transaction("kv", "readwrite")
      tx.objectStore("kv").put(value, key)
      tx.oncomplete = tx.onerror = () => resolve()
    })
  }
}
