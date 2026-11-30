// Any dropdown with more than MANY options gets a search box
// (searchable_select_controller): nobody scans 1,500 vendors or 600 shelves
// by eye, least of all on a phone. Short ones stay native. Watches the page,
// so selects that arrive later (Turbo visits, frames, added rows) count too.
// A select can opt out with data-search="off" or in with data-search="on".
const MANY = 10

function mark(root) {
  const selects = root.matches?.("select") ? [root] : root.querySelectorAll?.("select") || []
  for (const select of selects) {
    if (select.multiple || select.size > 1 || !select.classList.contains("input")) continue
    const wanted = select.dataset.search === "on" || (select.dataset.search !== "off" && select.options.length > MANY)
    const controllers = (select.dataset.controller || "").split(/\s+/).filter(Boolean)
    if (wanted && !controllers.includes("searchable-select")) select.dataset.controller = [...controllers, "searchable-select"].join(" ")
  }
}

export function setupLongSelects() {
  // Needs the popover API (2023 on): older browsers keep the native select.
  if (!("popover" in HTMLElement.prototype)) return
  mark(document)
  new MutationObserver(records => {
    for (const record of records) for (const node of record.addedNodes) if (node.nodeType === 1) mark(node)
  }).observe(document.documentElement, { childList: true, subtree: true })
}
