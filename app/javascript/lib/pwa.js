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

export async function clearDeviceData() {
  try { navigator.serviceWorker?.controller?.postMessage({ type: "clear" }) } catch {}
  try { for (const key of await caches.keys()) await caches.delete(key) } catch {}
  try { await clearAll() } catch {}
  try { localStorage.removeItem(KEY) } catch {}
}
