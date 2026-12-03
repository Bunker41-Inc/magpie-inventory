import { Controller } from "@hotwired/stimulus"

// The offline page (home/offline): lists the counts the service worker has
// stored on this device, so opening the app with no connection still leads back
// to a count. Each link loads the page in full, which the worker answers with
// the stored copy.
const PAGES = "pages-v1" // the service worker's page cache (pwa/service-worker.js)
const OFFLINE_URL = "/offline"

export default class extends Controller {
  static targets = ["section", "list"]

  async connect() {
    let pages = []
    try { pages = await storedPages() } catch { return }
    if (pages.length === 0) return

    this.listTarget.replaceChildren(...pages.map(({ url, label }) => {
      const link = document.createElement("a")
      link.href = url
      link.dataset.turbo = "false"
      link.className = "row-link font-medium"
      link.textContent = label
      const item = document.createElement("li")
      item.append(link)
      return item
    }))
    this.sectionTarget.hidden = false
  }
}

// Newest first; one link per label, since the same count can be stored at
// several addresses (a page of lines, a filter).
async function storedPages() {
  if (!("caches" in window) || !(await caches.has(PAGES))) return []
  const cache = await caches.open(PAGES)
  const seen = new Set()
  const pages = []
  for (const request of (await cache.keys()).reverse()) {
    if (new URL(request.url).pathname === OFFLINE_URL) continue
    const html = await (await cache.match(request))?.text()
    if (!html) continue
    const doc = new DOMParser().parseFromString(html, "text/html")
    const label = doc.querySelector('meta[name="offline-label"]')?.content || doc.title
    if (!label || seen.has(label)) continue
    seen.add(label)
    pages.push({ url: request.url, label })
  }
  return pages
}
