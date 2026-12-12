// The hand tally clicker's buttons (ADR-058) press in under a finger, so every tap shows it landed. CSS :active alone
// isn't enough: iPhone Safari and the apps' web views often skip it on a tap, and a quick tap is over before the
// press has shown. So a finger, mouse or key going down marks the button .is-pressed and keeps it there long enough to
// see, even for the quickest tap. A button that won't do anything (disabled, or aria-disabled like −1 at zero) stays up.
const PRESSABLE = [
  ".plunger", ".knob", ".btn-key", ".head-trigger", ".head-shutter", ".head-photo",
  ".slide-switch > button", ".head-tape-jump", ".head-tape-undo"
].join(", ")

const HOLD = 110 // ms: the shortest press that still reads as one

const downAt = new WeakMap()
const timers = new WeakMap()
const held = new Map() // pointerId → the button under it

export function pressable(target) {
  const button = target instanceof Element ? target.closest(PRESSABLE) : null
  if (!button || button.disabled || button.getAttribute("aria-disabled") === "true") return null
  return button
}

export function pressIn(button) {
  clearTimeout(timers.get(button))
  downAt.set(button, performance.now())
  button.classList.add("is-pressed")
}

export function letGo(button) {
  if (!button?.classList.contains("is-pressed")) return
  const left = HOLD - (performance.now() - (downAt.get(button) || 0))
  clearTimeout(timers.get(button))
  timers.set(button, setTimeout(() => button.classList.remove("is-pressed"), Math.max(0, left)))
}

export function setupPress() {
  const options = { capture: true, passive: true }

  document.addEventListener("pointerdown", event => {
    if (event.button > 0) return // the mouse's other buttons
    const button = pressable(event.target)
    if (!button) return
    held.set(event.pointerId, button)
    pressIn(button)
  }, options)

  // Lifted, or taken over by a scroll (pointercancel), wherever the finger is by then.
  const lift = event => {
    letGo(held.get(event.pointerId))
    held.delete(event.pointerId)
  }
  document.addEventListener("pointerup", lift, options)
  document.addEventListener("pointercancel", lift, options)

  // Keys: Space presses on the way down and clicks on the way up; Enter clicks at once, so it's a short press.
  document.addEventListener("keydown", event => {
    if (event.repeat || (event.key !== " " && event.key !== "Enter")) return
    const button = pressable(event.target)
    if (!button) return
    pressIn(button)
    if (event.key === "Enter") letGo(button)
  }, options)
  document.addEventListener("keyup", event => {
    if (event.key === " ") letGo(pressable(event.target))
  }, options)
  // A page change mid-press: nothing left held.
  document.addEventListener("turbo:before-cache", () => {
    document.querySelectorAll(".is-pressed").forEach(button => button.classList.remove("is-pressed"))
    held.clear()
  })
}
