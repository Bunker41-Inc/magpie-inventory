// Registers the service worker and keeps device-local data tied to the
// signed-in person: if a different user (or nobody) is signed in now, cached
// pages and other users' offline queues are removed.
import { clearAll } from "lib/outbox"

const KEY = "magpie.offline-user"
const PAGES = "pages-v1" // the service worker's page cache (pwa/service-worker.js)
const OFFLINE_URL = "/offline"

export async function setupPWA() {
  if (!("serviceWorker" in navigator)) return
  try { await navigator.serviceWorker.register("/service-worker.js", { scope: "/" }) } catch (e) { console.warn("[pwa] registration failed", e) }

  const user = document.querySelector('meta[name="current-user"]')?.content || ""
  let previous = null
  try { previous = localStorage.getItem(KEY) } catch {}
  if (user && previous && previous !== user) await clearDeviceData({ keep: user })
  try { if (user) localStorage.setItem(KEY, user) } catch {}
}

// The server answered: a page that's the copy stored on the device (data-offline-copy, pwa/service-worker.js) is now
// just this page, and the offline banner goes (connection_controller.js).
export function serverReached() {
  if (!document.body.hasAttribute("data-offline-copy")) return
  document.body.removeAttribute("data-offline-copy")
  window.dispatchEvent(new CustomEvent("app:connection-changed"))
}

// keep: the signed-in person, on an account switch. What's kept for anyone else goes; theirs stays (lib/outbox clearAll).
export async function clearDeviceData({ keep = null } = {}) {
  // The page and the worker share these caches, so deleting them here is enough. The offline page goes back straight
  // away: opening the app with no connection shows it. (Asking the worker to clear as well raced with this: the
  // offline page it put back could be deleted after, leaving bare text.)
  try { for (const key of await caches.keys()) await caches.delete(key) } catch {}
  try { await caches.open(PAGES).then(cache => cache.add(new Request(OFFLINE_URL, { cache: "reload" }))) } catch {}
  try { await clearAll({ keep }) } catch {}
  try { localStorage.removeItem(KEY) } catch {}
  const prefixes = [ "magpie.offline-synced:", "magpie.shopping:" ]
  const theirOwn = (k) => keep && prefixes.some(prefix => k.startsWith(`${prefix}${keep}:`))
  try { Object.keys(localStorage).filter(k => prefixes.some(prefix => k.startsWith(prefix)) && !theirOwn(k)).forEach(k => localStorage.removeItem(k)) } catch {}
}

// The camera's barcode reader (zxing) loads only when the camera opens, so a phone that never scanned online had no
// copy of it to scan with offline. Fetching it once, when the network is free, puts it in the worker's asset cache.
// Browsers with a built-in barcode reader don't need it.
let scannerWarmed = false
export function warmScanner() {
  if (scannerWarmed || "BarcodeDetector" in window || !navigator.onLine || !import.meta.resolve) return
  scannerWarmed = true
  const idle = window.requestIdleCallback || (callback => setTimeout(callback, 2000))
  idle(() => {
    for (const name of ["@zxing/browser", "@zxing/library", "ts-custom-error"]) {
      try { fetch(import.meta.resolve(name), { credentials: "same-origin" }).catch(() => {}) } catch {}
    }
  })
}
