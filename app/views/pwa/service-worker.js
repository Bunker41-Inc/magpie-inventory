// Service worker. Deliberately conservative:
//
// * Fingerprinted assets (/assets/*) are cached on first use (immutable).
// * Pages are network-first. A page is stored for offline use ONLY when the
//   server marks it with `X-Offline-Cacheable: 1` (the counting screen), and
//   forgotten once the server stops marking it (counting finished, or you're no
//   longer counting it). Everything else is never cached, so authenticated data
//   isn't kept on the device by accident. At most MAX_PAGES are kept.
// * One copy per page, whatever its query string: a count's tabs, locations,
//   searches and pages all share it. Offline, the counting screen draws the view
//   that was asked for from the count's lines on the device (count_session_controller.js).
// * A page the server marks `X-Offline-Shell: 1` (an item's page) is kept once
//   for every page of its kind (`/o/acme/items/:id`): offline, it's drawn for the
//   item asked for from what the device keeps (offline_view_controller.js, ADR-048).
// * The page can ask for screens to be kept before they're opened ("warm"), so
//   they work offline even if nobody opened them online.
// * That covers pages opened by tapping a link, which Turbo fetches rather than
//   loads, as well as full page loads. A tap that can't reach the server is
//   answered from the device too, rather than failing: a browser would then load
//   the page in full and get here anyway, but the iOS and Android apps would
//   show their "You're offline" screen instead.
// * Offline, a stored page is answered with its copy, marked with
//   `data-offline-copy` on <body> (and `data-offline-shell` for a kind's copy),
//   and anything else with the offline page,
//   which lists the stored counts (saved_counts_controller.js).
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
  if (event.data?.type === "warm") event.waitUntil(warm(event.data.urls || []))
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
    event.respondWith(networkFirst(event))
  } else if (isTurboVisit(request)) {
    event.respondWith(networkFirst(event, { fallback: !isPrefetch(request) }))
  }
})

// Tapping a link makes Turbo fetch the next page instead of loading it. Frame
// requests are left alone: they aren't whole pages.
function isTurboVisit(request) {
  return request.headers.has("X-Turbo-Request-Id") && !request.headers.has("Turbo-Frame") &&
    (request.headers.get("Accept") || "").includes("text/html")
}

// Turbo fetching a link ahead of a tap. Answering it from the device would stand
// in for the real page for a few seconds, even once the connection is back.
function isPrefetch(request) {
  return (request.headers.get("X-Sec-Purpose") || "").includes("prefetch")
}

async function cacheFirst(request) {
  const cache = await caches.open(ASSETS)
  const cached = await cache.match(request)
  if (cached) return cached
  const response = await fetch(request)
  if (response.ok) cache.put(request, response.clone())
  return response
}

async function networkFirst(event, { fallback = true } = {}) {
  const request = event.request
  let response
  try {
    response = await fetch(request)
  } catch (error) {
    if (!fallback) throw error
    return offlineResponse(request.url)
  }
  event.waitUntil(keep(request.url, response.clone()))
  return response
}

// The page's stored copy, marked as one, its kind's copy, or the offline page.
async function offlineResponse(url) {
  const cache = await caches.open(PAGES)
  const stored = await storedCopy(cache, url)
  if (stored) return markOfflineCopy(stored)
  const shell = await cache.match(shellKey(url))
  if (shell) return markOfflineCopy(shell, { shell: true })
  return (await cache.match(OFFLINE_URL)) || new Response("You're offline.", { status: 503, headers: { "Content-Type": "text/plain" } })
}

async function markOfflineCopy(response, { shell = false } = {}) {
  const html = (await response.text()).replace(/<body\b/i, shell ? "<body data-offline-copy data-offline-shell" : "<body data-offline-copy")
  return new Response(html, { status: 200, headers: { "Content-Type": "text/html; charset=utf-8" } })
}

// Every page of a kind shares one copy: /o/acme/items/12 and /o/acme/items/40 are /o/acme/items/:id.
function shellKey(url) {
  const { origin, pathname } = new URL(url)
  return origin + pathname.replace(/\/\d+(?=\/|$)/g, "/:id")
}

// Screens the page wants kept, fetched now unless a copy is already here.
async function warm(urls) {
  const cache = await caches.open(PAGES)
  for (const path of urls) {
    try {
      const url = new URL(path, self.location.origin).href
      if (await storedCopy(cache, url) || await cache.match(shellKey(url))) continue
      const response = await fetch(url, { credentials: "same-origin", headers: { Accept: "text/html", "X-Offline-Warm": "1" } })
      await keep(url, response)
    } catch {}
  }
}

// Stored under the address without its query string. Copies kept by earlier
// versions of this file still carry one, so any copy of the page will do.
async function storedCopy(cache, url) {
  const exact = await cache.match(pageKey(url))
  if (exact) return exact
  const path = new URL(url).pathname
  for (const request of (await cache.keys()).reverse()) {
    if (new URL(request.url).pathname === path) return cache.match(request)
  }
  return null
}

function pageKey(url) {
  const { origin, pathname } = new URL(url)
  return origin + pathname
}

// Stores a page the server marks for offline use and forgets one it no longer
// marks. A server error leaves a stored copy alone: it says nothing about the page.
async function keep(url, response) {
  const path = new URL(url).pathname
  if (path === OFFLINE_URL) return
  const cache = await caches.open(PAGES)
  // A kind's copy is replaced by a newer one, never forgotten because one page of the kind isn't kept.
  if (response.ok && response.headers.get("X-Offline-Shell") === "1") return cache.put(shellKey(url), response)
  const copies = (await cache.keys()).filter(r => new URL(r.url).pathname === path)
  if (response.ok && response.headers.get("X-Offline-Cacheable") === "1") {
    for (const old of copies) await cache.delete(old)
    await cache.put(pageKey(url), response)
    // Storing a page again moves it to the end, so the oldest come first.
    const pages = (await cache.keys()).filter(r => new URL(r.url).pathname !== OFFLINE_URL && !r.url.includes("/:id"))
    for (const old of pages.slice(0, Math.max(0, pages.length - MAX_PAGES))) await cache.delete(old)
  } else if (response.status < 500) {
    for (const old of copies) await cache.delete(old)
  }
}
