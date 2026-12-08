import { Controller } from "@hotwired/stimulus"

// Scrolls a horizontal strip so its current item ([aria-current]) is in view,
// e.g. the open category in the item list's category row on phones. Leaves it
// alone when the item is already fully visible, including when the strip
// doesn't overflow (wider screens show it as a grid). Aligns the item to the
// strip's left padding, which is where scroll snapping would put it anyway.
export default class extends Controller {
  connect() {
    const current = this.element.querySelector("[aria-current]")
    if (!current) return
    const strip = this.element
    const pad = parseFloat(getComputedStyle(strip).scrollPaddingLeft) || 0
    const left = current.getBoundingClientRect().left - strip.getBoundingClientRect().left
    if (left >= pad && left + current.offsetWidth <= strip.clientWidth - pad) return
    strip.scrollLeft += left - pad
  }
}
