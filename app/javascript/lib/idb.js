// Opening Magpie's IndexedDB databases on this device (lib/outbox, lib/kv, lib/offline_store).
//
// A connection lets go when another page asks to delete its database (signing out, lib/outbox#clearAll) or to
// upgrade it. Held on to, that request waits until every page holding it is closed, and anything that opens the
// database meanwhile waits behind it: the check for changes not sent yet never finished, so Sign out did nothing.
// After letting go, the next use opens it again.
//
// connect(name, version, upgrade) returns a function giving the open database, or null where IndexedDB isn't
// available (some private windows), for the caller's own fallback.
export function connect(name, version, upgrade) {
  if (!("indexedDB" in window)) return () => Promise.resolve(null)
  let ready = null
  return () => (ready ||= new Promise((resolve, reject) => {
    const request = indexedDB.open(name, version)
    request.onupgradeneeded = (event) => upgrade(request.result, event)
    request.onsuccess = () => {
      const db = request.result
      db.onversionchange = () => { db.close(); ready = null }
      resolve(db)
    }
    request.onerror = () => reject(request.error)
  }).catch(() => null))
}
