// Service worker. Deliberately conservative:
//
// * Fingerprinted assets (/assets/*) are cached on first use (immutable).
// * Pages are network-first. A page is stored for offline use ONLY when the
//   server marks it with `X-Offline-Cacheable: 1` (the counting screen), and
//   forgotten once the server stops marking it (counting finished, or you're no
//   longer counting it). Everything else is never cached, so authenticated data
//   isn't kept on the device by accident. At most MAX_PAGES are kept.
// * That covers pages opened by tapping a link, which Turbo fetches rather than
//   loads, as well as full page loads.
// * Offline page loads fall back to the stored copy of that page, or to the
//   offline page, which lists the stored counts (saved_counts_controller.js).
// * Non-GET requests and JSON are never intercepted; the app's outbox handles
//   retries with idempotency keys.
// * The page asks the worker to wipe everything on sign-out or account change.
//
// The cache names stay the same across updates, so counts already stored on a
// device survive a new version of this file. saved_counts_controller.js reads
// PAGES too.
const VERSION = "v1"
const ASSETS = `assets-${VERSION}`
const PAGES = `pages-${VERSION}`
const OFFLINE_URL = "/offline"
const MAX_PAGES = 20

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
    event.respondWith(networkFirstNavigation(event))
  } else if (isTurboVisit(request)) {
    event.respondWith(fetchAndKeep(event))
  }
})

// Tapping a link makes Turbo fetch the next page instead of loading it. If that
// fetch fails, Turbo loads the page instead, which comes back through
// networkFirstNavigation. Frame requests are left alone: they aren't whole pages.
function isTurboVisit(request) {
  return request.headers.has("X-Turbo-Request-Id") && !request.headers.has("Turbo-Frame") &&
    (request.headers.get("Accept") || "").includes("text/html")
}

async function cacheFirst(request) {
  const cache = await caches.open(ASSETS)
  const cached = await cache.match(request)
  if (cached) return cached
  const response = await fetch(request)
  if (response.ok) cache.put(request, response.clone())
  return response
}

async function fetchAndKeep(event) {
  const response = await fetch(event.request)
  event.waitUntil(keep(event.request.url, response.clone()))
  return response
}

async function networkFirstNavigation(event) {
  const request = event.request
  let response
  try {
    response = await fetch(request)
  } catch {
    const cache = await caches.open(PAGES)
    const cached = await cache.match(request.url)
    if (cached) return cached
    return (await cache.match(OFFLINE_URL)) || new Response("You're offline.", { status: 503, headers: { "Content-Type": "text/plain" } })
  }
  event.waitUntil(keep(request.url, response.clone()))
  return response
}

// Stores a page the server marks for offline use and forgets one it no longer
// marks. A server error leaves a stored copy alone: it says nothing about the page.
async function keep(url, response) {
  if (new URL(url).pathname === OFFLINE_URL) return
  const cache = await caches.open(PAGES)
  if (response.ok && response.headers.get("X-Offline-Cacheable") === "1") {
    await cache.put(url, response)
    // Storing a page again moves it to the end, so the oldest come first.
    const pages = (await cache.keys()).filter(r => new URL(r.url).pathname !== OFFLINE_URL)
    for (const old of pages.slice(0, Math.max(0, pages.length - MAX_PAGES))) await cache.delete(old)
  } else if (response.status < 500) {
    await cache.delete(url)
  }
}
