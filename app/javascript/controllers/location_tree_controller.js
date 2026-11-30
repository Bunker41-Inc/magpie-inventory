import { Controller } from "@hotwired/stimulus"

// The locations tree: open and close a parent, expand or collapse everything,
// and filter by name. While filtering, each match shows with its parents,
// whatever is collapsed; clearing the filter returns to the open/closed state.
export default class extends Controller {
  static targets = ["tree", "node", "filter", "empty", "query", "status"]

  // Turbo restores this page from its cache on Back with rows as they were
  // left; the typed filter may not come back with them, so reapply it.
  connect() { this.filter() }

  toggle(event) {
    const node = event.currentTarget.closest("li")
    this.setCollapsed(node, !node.hasAttribute("data-collapsed"))
  }

  expandAll() { this.parents.forEach((node) => this.setCollapsed(node, false)) }
  collapseAll() { this.parents.forEach((node) => this.setCollapsed(node, true)) }

  filter() {
    const typed = this.hasFilterTarget ? this.filterTarget.value.trim() : ""
    const query = this.normalize(typed)
    this.treeTarget.toggleAttribute("data-filtering", query !== "")

    const shown = new Set()
    this.nodeTargets.forEach((node) => {
      if (query && !this.normalize(node.dataset.name).includes(query)) return
      for (let n = node; n && this.treeTarget.contains(n); n = n.parentElement.closest("li")) shown.add(n)
    })
    this.nodeTargets.forEach((node) => { node.hidden = !shown.has(node) })

    const none = query !== "" && shown.size === 0
    this.treeTarget.hidden = none
    this.emptyTarget.hidden = !none
    this.queryTarget.textContent = typed
    const count = query ? this.matchCount(query) : 0
    this.statusTarget.textContent = query ? `${count || "No"} ${count === 1 ? "location matches" : "locations match"}` : ""
  }

  clearFilter() {
    if (!this.filterTarget.value) return
    this.filterTarget.value = ""
    this.filter()
  }

  setCollapsed(node, collapsed) {
    node.toggleAttribute("data-collapsed", collapsed)
    node.querySelector(":scope > div > [aria-expanded]")?.setAttribute("aria-expanded", String(!collapsed))
  }

  matchCount(query) { return this.nodeTargets.filter((node) => this.normalize(node.dataset.name).includes(query)).length }

  get parents() { return this.nodeTargets.filter((node) => node.querySelector(":scope > ul")) }

  normalize(text) { return text.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase() }
}
