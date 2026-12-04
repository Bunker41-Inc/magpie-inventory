import { Controller } from "@hotwired/stimulus"

// The offline page (home/offline): lists the counts the service worker has
// stored on this device, and the items list of each organization, so opening
// the app with no connection still leads back to them. Each link loads the page
// in full, which the worker answers with the stored copy.
const PAGES = "pages-v1" // the service worker's page cache (pwa/service-worker.js)
const OFFLINE_URL = "/offline"

export default class extends Controller {
  static targets = ["section", "list", "itemsSection", "itemsList"]

  async connect() {
    let pages = []
    try { pages = await storedPages() } catch { return }
    const counts = pages.filter(page => page.kind === "count")
    const items = pages.filter(page => page.kind === "items")
    if (counts.length) { this.listTarget.replaceChildren(...counts.map(row)); this.sectionTarget.hidden = false }
    if (items.length) { this.itemsListTarget.replaceChildren(...items.map(row)); this.itemsSectionTarget.hidden = false }
  }
}

function row({ url, label }) {
  const link = document.createElement("a")
  link.href = url
  link.dataset.turbo = "false"
  link.className = "row-link font-medium"
  link.textContent = label
  const item = document.createElement("li")
  item.append(link)
  return item
}

// Newest first; one link per label. Counts name themselves (meta offline-label), as does the items list of each
// organization (meta offline-items-label); an item's page kept for every item (/items/:id) isn't listed.
async function storedPages() {
  if (!("caches" in window) || !(await caches.has(PAGES))) return []
  const cache = await caches.open(PAGES)
  const seen = new Set()
  const pages = []
  for (const request of (await cache.keys()).reverse()) {
    if (new URL(request.url).pathname === OFFLINE_URL || request.url.includes("/:id")) continue
    const html = await (await cache.match(request))?.text()
    if (!html) continue
    const doc = new DOMParser().parseFromString(html, "text/html")
    const count = doc.querySelector('meta[name="offline-label"]')?.content
    const items = doc.querySelector('meta[name="offline-items-label"]')?.content
    const label = count || items
    if (!label || seen.has(label)) continue
    seen.add(label)
    pages.push({ url: request.url, label, kind: count ? "count" : "items" })
  }
  return pages
}
