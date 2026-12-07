import { Controller } from "@hotwired/stimulus"

const format = n => String(Math.round(n * 10000) / 10000)

// One line at a time (ADR-058), for lists where each line gets a number entered by hand, often on a phone with full
// hands: receiving a delivery and picking. The list is still the page's own: this shows only the current line, with
// the tally clicker under it (the panel, shared/_walk_panel), and a switch back to the whole list. Touch screens
// start one at a time and remember the choice, per screen; computers always open on the list.
//
// The page marks its lines [data-walk-step="<id>"], in order, and any rows that belong to a line
// [data-walk-with="<id>"]; the number lives in the line's [data-walk-input]. On the line: data-walk-detail (the text
// under the number), data-walk-max and data-walk-max-text (a ceiling and what to say at it), data-walk-plain (no
// clicker for this line, this note instead) and data-walk-done. [data-walk-hide] is only for the list.
//
// Each change is told to the page as "walk:change" on the line ({ id, value, delta, mode }). With write (a form sent
// later) it's written into the line's input too; otherwise the page records it and says "walk:sent" ({ lineId, own })
// once it's answered, so the clicker shows what was recorded; a scan the page recorded moves to its line.
// "walk:refresh" means the page changed a number itself. Past the last line comes the end: what's left to do, and the
// page's finishing button ([data-walk-target="finish"] holds its submit button) pressed from here.
export default class extends Controller {
  static targets = ["modeBar", "modeButton", "panel", "position", "back", "next", "counter", "plain", "finish",
                    "end", "endTitle", "endBody", "endLeft", "finishButton"]
  static values = { key: String, write: Boolean, noun: { type: String, default: "Item" }, endText: String }

  connect() {
    if (this.steps.length === 0) return
    this.touch = !!window.matchMedia?.("(pointer: coarse)").matches
    let stored = null
    if (this.touch) try { stored = localStorage.getItem(this.storageKey) } catch {}
    this.mode = ["one", "list"].includes(stored) ? stored : (this.touch ? "one" : "list")
    this.inflight = 0
    this.scrollOnce = true
    this.modeBarTarget.hidden = false
    // Lines the page draws again (picking re-renders a line after each pick) are marked again.
    this.observer = new MutationObserver(() => this.mark())
    this.observer.observe(this.element, { childList: true, subtree: true })
    this.apply()
  }

  disconnect() { this.observer?.disconnect() }

  get storageKey() { return `magpie:walk-mode:${this.keyValue}` }
  get steps() { return [...this.element.querySelectorAll("[data-walk-step]")] }
  step(id = this.current) { return id == null ? null : this.element.querySelector(`[data-walk-step="${id}"]`) }
  get counter() { return this.counterTarget.querySelector("[data-controller~='counter']") }

  choose(event) {
    this.mode = event.currentTarget.dataset.mode
    if (this.touch) try { localStorage.setItem(this.storageKey, this.mode) } catch {}
    this.scrollOnce = this.mode === "one"
    this.apply()
  }

  apply() {
    const one = this.mode === "one"
    this.modeButtonTargets.forEach(button => button.setAttribute("aria-pressed", String(button.dataset.mode === this.mode)))
    this.element.toggleAttribute("data-walking", one)
    if (!one) this.element.removeAttribute("data-walk-ended")
    this.panelTarget.hidden = !one
    if (one) {
      if (!this.step()) this.current = (this.steps.find(step => !this.done(step)) || this.steps[0]).dataset.walkStep
      this.show()
    } else this.mark()
  }

  // The current line and its rows are the ones shown (CSS hides the rest while walking).
  mark() {
    const one = this.mode === "one"
    this.element.querySelectorAll("[data-walk-step], [data-walk-with]").forEach(node => {
      node.toggleAttribute("data-walk-current", one && (node.dataset.walkStep ?? node.dataset.walkWith) === String(this.current))
    })
  }

  show({ focus = false } = {}) {
    const step = this.step()
    if (!step) return
    this.ended = null
    this.element.removeAttribute("data-walk-ended")
    this.endTarget.hidden = true
    this.finishButtonTarget.hidden = true
    this.nextTarget.hidden = false
    this.mark()
    const rows = [step, ...this.element.querySelectorAll(`[data-walk-with="${this.current}"]`)]
    if (rows.at(-1).nextElementSibling !== this.panelTarget) rows.at(-1).after(this.panelTarget)
    const counting = !!step.querySelector("[data-walk-input]") && !step.dataset.walkPlain
    this.counterTarget.hidden = !counting
    this.plainTarget.hidden = counting
    this.plainTarget.textContent = step.dataset.walkPlain || ""
    if (counting) {
      const counter = this.counter
      counter.dataset.counterMaxValue = step.dataset.walkMax ?? ""
      counter.dataset.counterMaxTextValue = step.dataset.walkMaxText ?? ""
      this.syncCounter()
      counter.querySelector("[data-counter-target='detail']").textContent = step.dataset.walkDetail || ""
    }
    this.drawPosition()
    this.dispatch("show", { target: step, detail: { id: this.current } })
    this.place(focus)
  }

  // "Item 2 of 5 · 3 to go", and Next says Finish when nothing after this line is left to do.
  drawPosition() {
    if (!this.step()) return
    const steps = this.steps
    const at = steps.findIndex(step => step.dataset.walkStep === String(this.current))
    const left = steps.filter(step => !this.done(step)).length
    const name = steps[at]?.dataset.walkName
    this.positionTarget.replaceChildren(`${this.nounValue} ${at + 1} of ${steps.length}`,
      ...(name ? [Object.assign(document.createElement("span"), { className: "sr-only", textContent: `: ${name}` })] : []),
      ` · ${left} to go`)
    this.backTarget.hidden = at <= 0
    const more = steps.slice(at + 1).some(step => !this.done(step))
    this.nextTarget.querySelector("[data-role='label']").textContent = more ? `Next ${this.nounValue.toLowerCase()}` : "Finish"
  }

  // On a phone the line goes to the top of the screen, the first time and after Next or Back, so the clicker and
  // Next fit above the tab bar. On a bigger screen it's only brought into view after a move.
  place(focus) {
    const phone = window.innerWidth < 640
    const first = this.scrollOnce && phone
    this.scrollOnce = false
    if (focus || first) this.step()?.scrollIntoView({ block: phone ? "start" : "nearest" })
    if (focus) this.positionTarget.focus({ preventScroll: true })
  }

  done(step) {
    if (step.hasAttribute("data-walk-done")) return true
    const value = step.querySelector("[data-walk-input]")?.value.trim()
    if (!value) return false
    const max = parseFloat(step.dataset.walkMax)
    return Number.isFinite(max) ? parseFloat(value) >= max : true
  }

  // The next line still to do after this one; past the last, on to finishing.
  next() {
    const steps = this.steps
    const at = steps.findIndex(step => step.dataset.walkStep === String(this.current))
    const target = steps.slice(at + 1).find(step => !this.done(step))
    if (!target) return this.finish()
    this.current = target.dataset.walkStep
    this.show({ focus: true })
  }

  back() {
    if (this.ended) { this.current = this.ended; return this.show({ focus: true }) }
    const steps = this.steps
    const at = steps.findIndex(step => step.dataset.walkStep === String(this.current))
    if (at <= 0) return
    this.current = steps[at - 1].dataset.walkStep
    this.show({ focus: true })
  }

  // The end: the lines put away, what's still to do (with a way back to it), and the page's own finishing button
  // (Add to stock, Complete pick list), pressed for it so its checks and offline saving still apply.
  finish() {
    const left = this.steps.filter(step => !this.done(step))
    this.ended = this.current
    this.current = null
    this.element.setAttribute("data-walk-ended", "") // the page's own button is pressed from the end, so it's put away
    this.mark()
    this.counterTarget.hidden = true
    this.plainTarget.hidden = true
    this.nextTarget.hidden = true
    this.endTarget.hidden = false
    this.positionTarget.textContent = ""
    this.backTarget.hidden = false
    const noun = this.nounValue.toLowerCase()
    const plural = count => `${count.toLocaleString()} ${noun}${count === 1 ? "" : "s"}`
    this.endTitleTarget.textContent = left.length ? "That's the end of the list" : `That's every ${noun}`
    this.endBodyTarget.textContent = [left.length ? `${plural(left.length)} still to do.` : null, this.endTextValue || null].filter(Boolean).join(" ")
    this.endLeftTarget.hidden = left.length === 0
    this.endLeftTarget.textContent = left.length === 1 ? "Go to it" : "Go to the first one"
    const submit = this.submitButton
    this.finishButtonTarget.hidden = !submit
    if (submit) this.finishButtonTarget.textContent = submit.value || submit.textContent.trim()
    this.panelTarget.scrollIntoView({ block: window.innerWidth < 640 ? "start" : "nearest" })
    this.endTitleTarget.focus({ preventScroll: true })
  }

  get submitButton() { return this.hasFinishTarget ? this.finishTarget.querySelector("[type='submit']") : null }

  submit() { this.submitButton?.click() }

  firstLeft() {
    const step = this.steps.find(candidate => !this.done(candidate))
    if (!step) return
    this.current = step.dataset.walkStep
    this.show({ focus: true })
  }

  // ---- the clicker and the page ----------------------------------------------------

  changed(event) {
    const step = this.step()
    if (!step) return
    const { value, delta, mode } = event.detail
    if (this.writeValue) {
      const input = step.querySelector("[data-walk-input]")
      if (input) input.value = format(value)
    } else this.inflight++
    this.dispatch("change", { target: step, detail: { id: this.current, value, delta, mode } })
    this.drawPosition()
  }

  typed() { this.nextTarget.focus() }

  refresh() {
    if (this.mode !== "one" || this.inflight) return
    this.syncCounter()
    this.drawPosition()
  }

  sent(event) {
    const { lineId, own } = event.detail || {}
    if (this.mode !== "one") return
    if (own) this.inflight = Math.max(0, this.inflight - 1)
    else if (lineId != null && String(lineId) !== String(this.current) && this.step(lineId)) {
      this.current = String(lineId)
      return this.show()
    }
    if (!this.inflight) this.syncCounter()
    this.drawPosition()
  }

  syncCounter() {
    const input = this.step()?.querySelector("[data-walk-input]")
    if (input && this.counter) this.counter.dataset.counterValueValue = input.value.trim()
  }
}
