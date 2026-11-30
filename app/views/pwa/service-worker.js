// Service worker. Deliberately conservative:
//
// * Fingerprinted assets (/assets/*) are cached on first use (immutable).
// * Page navigations are network-first. A page is stored for offline use ONLY
//   when the server marks it with `X-Offline-Cacheable: 1` (the counting
//   screen). Everything else is never cached, so authenticated data isn't
//   kept on the device by accident.
// * Offline navigations fall back to the cached copy of that page, or to the
//   offline page.
// * Non-GET requests and JSON are never intercepted; the app's outbox handles
//   retries with idempotency keys.
// * The page asks the worker to wipe everything on sign-out or account change.
const VERSION = "v1"
const ASSETS = `assets-${VERSION}`
const PAGES = `pages-${VERSION}`
const OFFLINE_URL = "/offline"

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(PAGES).then(cache => cache.add(new Request(OFFLINE_URL, { cache: "reload" }))).then(() => self.skipWaiting()))
})

self.addEventListener("activate", (event) => {
  event.waitUntil((async () => {
    const keep = [ASSETS, PAGES]
    for (const key of await caches.keys()) if (!keep.includes(key)) await caches.delete(key)
    await self.clients.claim()
  })())
})

self.addEventListener("message", (event) => {
  if (event.data?.type === "clear") {
    event.waitUntil((async () => {
      for (const key of await caches.keys()) await caches.delete(key)
      await caches.open(PAGES).then(cache => cache.add(OFFLINE_URL)).catch(() => {})
    })())
  }
})

self.addEventListener("fetch", (event) => {
  const request = event.request
  if (request.method !== "GET") return
  const url = new URL(request.url)
  if (url.origin !== self.location.origin) return

  if (url.pathname.startsWith("/assets/")) {
    event.respondWith(cacheFirst(request))
    return
  }

  if (request.mode === "navigate") {
    event.respondWith(networkFirstNavigation(request))
  }
})

async function cacheFirst(request) {
  const cache = await caches.open(ASSETS)
  const cached = await cache.match(request)
  if (cached) return cached
  const response = await fetch(request)
  if (response.ok) cache.put(request, response.clone())
  return response
}

async function networkFirstNavigation(request) {
  const cache = await caches.open(PAGES)
  try {
    const response = await fetch(request)
    if (response.ok && response.headers.get("X-Offline-Cacheable") === "1") {
      cache.put(request.url, response.clone())
    }
    return response
  } catch {
    const cached = await cache.match(request.url)
    if (cached) return cached
    return (await cache.match(OFFLINE_URL)) || new Response("You're offline.", { status: 503, headers: { "Content-Type": "text/plain" } })
  }
}
