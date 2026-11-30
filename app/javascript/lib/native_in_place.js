// Native apps only (body.native). Hotwire Native turns every Turbo visit to
// another URL into a new screen, even a "replace" visit, so filters, toggles
// and search redrew the whole screen, lost the scroll position and dropped the
// keyboard on every keystroke. A visit to the page's own URL is different: it
// stays in the page, and Turbo morphs it in place (turbo-refresh-method). So
// for links and GET forms marked data-turbo-action="replace" (in_place_visit,
// filter forms) that stay on this page, point Turbo's history at the new URL
// first, then refresh. The web and the installed web app never get here.
//
// A refresh keeps the scroll position (turbo-refresh-scroll), which suits a
// tab or a toggle at the top. The next page of a list is new content, though:
// links marked data-scroll-top (pagination) start it at the top, as the web
// does. Turbo's own per-visit scroll option doesn't survive the trip through
// the native app, so it's done here once the page has rendered.

const isNativeApp = () => document.body?.classList.contains("native")

let scrollTopFor = null

function refreshInPlace(url, { toTop = false } = {}) {
  const { navigator, visit } = window.Turbo
  navigator.history.replace(url, navigator.restorationIdentifier)
  scrollTopFor = toTop ? url.href : null
  visit(url.href, { action: "replace" })
}

function rendered() {
  if (scrollTopFor && scrollTopFor === window.location.href) window.scrollTo(0, 0)
  scrollTopFor = null
}

// Only same-page changes: another page is a new screen.
function inPlaceTarget(href) {
  const url = new URL(href, window.location.href)
  return url.origin === window.location.origin && url.pathname === window.location.pathname ? url : null
}

function clicked(event) {
  if (!isNativeApp() || event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
  const link = event.target.closest?.('a[href][data-turbo-action="replace"]')
  if (!link || (link.target && link.target !== "_self") || link.closest('[data-turbo="false"]')) return
  const url = inPlaceTarget(link.href)
  if (!url) return
  event.preventDefault()
  refreshInPlace(url, { toTop: link.hasAttribute("data-scroll-top") })
}

function submitted(event) {
  const form = event.target
  if (!isNativeApp() || event.defaultPrevented || !(form instanceof HTMLFormElement)) return
  const method = (event.submitter?.getAttribute("formmethod") || form.method).toLowerCase()
  if (method !== "get" || form.dataset.turboAction !== "replace") return
  const url = inPlaceTarget(event.submitter?.getAttribute("formaction") || form.action)
  if (!url) return
  url.search = new URLSearchParams(new FormData(form, event.submitter)).toString()
  event.preventDefault()
  refreshInPlace(url)
}

// A visit from script (a scan's result): on this same page it updates in
// place, as an in-place link does (one screen in the native apps; the web
// replaces the history entry). Another page is a normal visit.
export function visitFromScript(href) {
  const url = inPlaceTarget(href)
  if (!url) return window.Turbo.visit(href)
  if (isNativeApp()) refreshInPlace(url)
  else window.Turbo.visit(url.href, { action: "replace" })
}

// Capture phase: ahead of Turbo, which skips events already handled.
export function setupNativeInPlace() {
  document.addEventListener("click", clicked, true)
  document.addEventListener("submit", submitted, true)
  document.addEventListener("turbo:render", rendered)
}
