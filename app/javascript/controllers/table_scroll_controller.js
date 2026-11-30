import { Controller } from "@hotwired/stimulus"

// A wide table in a sideways-scrolling box whose identifying column stays put
// (cells with class "pinned", after an optional "pinned-lead" checkbox
// column). Built by the scroll_table helper. Marks the element while the
// table really is wider than its box (data-overflowing) and once it has been
// scrolled (data-scrolled), so the CSS can colour the moving headers apart
// from the pinned ones, and the "swipe" hint only shows when there is
// something to swipe.
export default class extends Controller {
  static targets = ["box", "hint", "line"]

  connect() {
    this.update = this.update.bind(this)
    this.observer = new ResizeObserver(this.update)
    this.observer.observe(this.box)
    const table = this.box.querySelector("table")
    if (table) this.observer.observe(table)
    this.box.addEventListener("scroll", this.update, { passive: true })
    this.update()
  }

  disconnect() {
    this.observer?.disconnect()
    this.box.removeEventListener("scroll", this.update)
  }

  update() {
    const overflowing = this.box.scrollWidth > this.box.clientWidth + 1
    this.element.toggleAttribute("data-overflowing", overflowing)
    this.element.toggleAttribute("data-scrolled", overflowing && this.box.scrollLeft > 0)
    this.hintTargets.forEach((hint) => { hint.hidden = !overflowing })
    this.lineTargets.forEach((line) => { line.hidden = !overflowing })
    // The pinned column sits just right of a pinned checkbox column, however wide that renders.
    const lead = this.box.querySelector("thead .pinned-lead")
    if (lead) this.element.style.setProperty("--pin-offset", `${lead.offsetWidth}px`)
  }

  get box() {
    return this.hasBoxTarget ? this.boxTarget : this.element
  }
}
