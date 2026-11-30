// Tiny IndexedDB key-value store, namespaced per user + organization.
function open(namespace) {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(`magpie-kv:${namespace}`, 1)
    request.onupgradeneeded = () => request.result.createObjectStore("kv")
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error)
  })
}

export class KV {
  constructor(namespace) {
    this.ready = ("indexedDB" in window) ? open(namespace).catch(() => null) : Promise.resolve(null)
  }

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
