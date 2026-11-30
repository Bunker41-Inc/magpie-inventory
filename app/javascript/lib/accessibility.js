// Screen-reader support that Turbo needs. Turbo swaps <body> instead of
// loading a page, so (1) live regions inside it arrive already filled and
// most screen readers never read them, and (2) nothing tells assistive
// technology that a new page opened. The #announcer regions are
// data-turbo-permanent, so they survive page changes.

// Queues a message for screen readers. Assertive interrupts (errors); polite
// waits for a pause. Messages are appended, so two in a row are both read.
export function announce(message, { assertive = false, delay = 100 } = {}) {
  const text = message?.replace(/\s+/g, " ").trim()
  if (!text) return
  setTimeout(() => {
    // Looked up now, not when called: during a Turbo render the page's own copy
    // of #announcer is briefly in place before the permanent one is moved back.
    const region = document.querySelector(`#announcer [aria-live="${assertive ? "assertive" : "polite"}"]`)
    if (!region) return
    const line = document.createElement("p")
    line.textContent = text
    region.append(line)
    setTimeout(() => line.remove(), 7000)
  }, delay)
}

function focusTarget(element) {
  if (!element.hasAttribute("tabindex") && element.tabIndex < 0) element.setAttribute("tabindex", "-1")
  element.focus()
}

// A form came back with errors: start at the error summary so it is read out
// and the person lands where they need to act.
function focusErrorSummary() {
  const summary = Array.from(document.querySelectorAll("main [role=alert]")).find(el => el.offsetParent !== null)
  if (summary) focusTarget(summary)
  return Boolean(summary)
}

export function setupAccessibility() {
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", focusErrorSummary)
  else focusErrorSummary()

  // Morph renders are either a form re-rendered with errors (same URL) or a
  // live refresh of the page someone is using; only the first should move focus.
  let submitting = false
  document.addEventListener("turbo:submit-start", () => { submitting = true })
  document.addEventListener("turbo:frame-render", () => { submitting = false })

  document.addEventListener("turbo:render", (event) => {
    // Previews of cached pages are replaced moments later.
    if (document.documentElement.hasAttribute("data-turbo-preview")) return
    const morph = event.detail?.renderMethod === "morph"
    const afterSubmit = submitting
    submitting = false
    if (morph && !afterSubmit) return

    // Turbo applies autofocus right after this event; decide once it has.
    setTimeout(() => {
      if (focusErrorSummary() || morph) return
      // A new page: behave like a page load. Keyboard focus starts at the
      // content unless the page focused a field itself (autofocus).
      const active = document.activeElement
      if (!active || active === document.body) document.getElementById("main")?.focus({ preventScroll: true })
      // The native apps announce screen changes themselves.
      if (!document.body.classList.contains("native")) announce(document.title, { delay: 50 })
    }, 0)
  })
}
