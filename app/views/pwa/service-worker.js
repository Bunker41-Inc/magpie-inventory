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
// * On a weak signal, a stored page is answered with its copy too, once the
//   server has taken SLOW_NETWORK_MS without answering (ADR-054). The server's
//   answer still updates what's stored when it comes.
// * Photos (an item's two sizes, a logo, a profile photo: /files/… with a
//   variant) are answered from the device once they've been shown, without
//   asking the server: what's at a photo's address never changes (ADR-087). The
//   iPhone app's web view fetched every photo on a list again each time someone
//   went back to it, though the server lets it keep them a year (ADR-088). At
//   most MAX_PHOTOS are kept, the oldest going first. Full-size originals and
//   other files aren't kept.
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
const PHOTOS = `photos-${VERSION}`
const PHOTO_SIZES = ["thumb", "medium", "icon"]
// About 4 KB a thumbnail and 20 KB an item page's size: a few megabytes at most.
const MAX_PHOTOS = 600
const OFFLINE_URL = "/offline"
const MAX_PAGES = 20
// How long a page waits for the server before the device's copy is shown instead. A weak signal (one bar, the door of
// a walk-in freezer) can leave a request hanging far longer than no signal, which fails at once. A page the device
// has no copy of keeps waiting: the server is the only place it can come from.
const SLOW_NETWORK_MS = 3000

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(PAGES).then(cache => cache.add(new Request(OFFLINE_URL, { cache: "reload" }))).then(() => self.skipWaiting()))
})

self.addEventListener("activate", (event) => {
  event.waitUntil((async () => {
    const keep = [ASSETS, PAGES, PHOTOS]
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

  if (isPhoto(url)) {
    event.respondWith(photoFirst(event))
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

// Turbo fetching a link ahead of a tap. One that fails isn't answered from the
// device: that would stand in for the real page for a few seconds, even once the
// connection is back. One that's slow is, as the tap would be, since the tap
// waits for it.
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

// /files/<signed id>?variant=thumb, under an organization (/o/acme/files/…) or not (your own profile photo).
function isPhoto(url) {
  return /^(\/o\/[^/]+)?\/files\/[^/]+$/.test(url.pathname) && PHOTO_SIZES.includes(url.searchParams.get("variant"))
}

// The device's copy, or the server's, kept once the page has it. Only a photo is kept: not a refusal, nor the sign-in
// page a signed-out request is sent to.
async function photoFirst(event) {
  const request = event.request
  const cache = await caches.open(PHOTOS)
  const kept = await cache.match(request, { ignoreVary: true })
  if (kept) return kept
  const response = await fetch(request)
  const photo = response.ok && !response.redirected && (response.headers.get("Content-Type") || "").startsWith("image/")
  if (photo) event.waitUntil(keepPhoto(cache, request, response.clone()))
  return response
}

async function keepPhoto(cache, request, response) {
  try {
    await cache.put(request, response)
    const photos = await cache.keys()
    for (const old of photos.slice(0, Math.max(0, photos.length - MAX_PHOTOS))) await cache.delete(old)
  } catch {}
}

async function networkFirst(event, { fallback = true } = {}) {
  const request = event.request
  const network = fetch(request)
  // Stored or forgotten whenever the server answers, also after the device's copy was shown for being slow. This is
  // the first thing to use the response, so it's copied before the page reads it.
  event.waitUntil(network.then(response => keep(request.url, response.clone()), () => {}))
  try {
    const answer = await Promise.race([ network, slow() ])
    return answer || await deviceCopy(request.url) || await network
  } catch (error) {
    if (!fallback) throw error
    return offlineResponse(request.url)
  }
}

// Settles with nothing once the server has taken too long.
function slow() {
  return new Promise(resolve => setTimeout(resolve, SLOW_NETWORK_MS, null))
}

// The device's copy, or the offline page.
async function offlineResponse(url) {
  return (await deviceCopy(url)) || (await caches.match(OFFLINE_URL, { cacheName: PAGES })) ||
    new Response("You're offline.", { status: 503, headers: { "Content-Type": "text/plain" } })
}

// The page's stored copy, marked as one, or its kind's copy.
async function deviceCopy(url) {
  const cache = await caches.open(PAGES)
  const stored = await storedCopy(cache, url)
  if (stored) return markOfflineCopy(stored)
  const shell = await cache.match(shellKey(url))
  if (shell) return markOfflineCopy(shell, { shell: true })
  return null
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
