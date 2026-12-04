// Registers the service worker and keeps device-local data tied to the
// signed-in person: if a different user (or nobody) is signed in now, cached
// pages and other users' offline queues are removed.
import { clearAll } from "lib/outbox"

const KEY = "magpie.offline-user"

export async function setupPWA() {
  if (!("serviceWorker" in navigator)) return
  try { await navigator.serviceWorker.register("/service-worker.js", { scope: "/" }) } catch (e) { console.warn("[pwa] registration failed", e) }

  const user = document.querySelector('meta[name="current-user"]')?.content || ""
  let previous = null
  try { previous = localStorage.getItem(KEY) } catch {}
  if (user && previous && previous !== user) await clearDeviceData()
  try { if (user) localStorage.setItem(KEY, user) } catch {}
}

// The server answered: a page that's the copy stored on the device (data-offline-copy, pwa/service-worker.js) is now
// just this page, and the offline banner goes (connection_controller.js).
export function serverReached() {
  if (!document.body.hasAttribute("data-offline-copy")) return
  document.body.removeAttribute("data-offline-copy")
  window.dispatchEvent(new CustomEvent("app:connection-changed"))
}

export async function clearDeviceData() {
  try { navigator.serviceWorker?.controller?.postMessage({ type: "clear" }) } catch {}
  try { for (const key of await caches.keys()) await caches.delete(key) } catch {}
  try { await clearAll() } catch {}
  try { localStorage.removeItem(KEY) } catch {}
  try { Object.keys(localStorage).filter(k => k.startsWith("magpie.offline-synced:")).forEach(k => localStorage.removeItem(k)) } catch {}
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
