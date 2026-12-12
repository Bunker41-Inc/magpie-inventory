import { Controller } from "@hotwired/stimulus"
import { buzz, takeOffAt } from "lib/tactile"
import { drawWheels } from "lib/wheels"

// How far the thumbwheel turns for each step: dragging it past one more of these counts one more.
const RIB = 16

const format = n => String(Math.round(n * 10000) / 10000)

// The hand tally clicker (ADR-058) for screens outside counting where one number is entered by hand: receiving, one
// line at a time (walk_controller). The window of digit wheels (tap it to type), a thumbwheel to drag
// with keys for ten at a time, then −1, the +1 plunger and a keyboard key at the bottom, where a thumb rests.
//
// It only shows and changes the number, from zero up to the max if there is one. What the number means is the
// page's business: it hears "counter:change" ({ value, delta, mode: "add" | "set" }) and sets the number back through
// the value. Counting keeps its own copy (count-session), which also handles packs and an entry per tap.
export default class extends Controller {
  static targets = ["wheels", "announce", "note", "type", "typeInput", "typeKey", "ribs", "takeOff"]
  static values = { value: String, max: String, maxText: String }

  connect() {
    this.rib = 0
    this.draw()
  }

  valueValueChanged() { this.draw() }
  maxValueChanged() { this.say("") }

  get number() { return this.valueValue === "" ? null : parseFloat(this.valueValue) }
  get limit() { return this.maxValue === "" ? Infinity : parseFloat(this.maxValue) }

  plus() { this.step(1) }
  minus() { this.step(-1) }
  plusTen() { this.step(10) }
  minusTen() { this.step(-10) }

  // Never below zero, never past the max (with the page's word for why).
  step(delta, { quiet = false } = {}) {
    const from = this.number ?? 0
    const to = Math.min(this.limit, Math.max(0, from + delta))
    if (to === from) {
      if (delta > 0 && from >= this.limit) this.say(this.maxTextValue)
      return
    }
    this.say("")
    this.rib += (to - from) * RIB
    this.turnRibs(this.rib)
    if (!quiet) buzz()
    this.change(to, "add", to - from)
  }

  change(value, mode, delta) {
    this.valueValue = format(value)
    this.announceSoon()
    this.dispatch("change", { detail: { value, delta, mode } })
  }

  // ---- typing: from the keyboard key, or by tapping the number ----------------
  // A box and a Set button rather than a form: the counter can sit inside the page's own form (receiving), where
  // Enter must set the number, not send the delivery.
  typeOpen() {
    this.typeTarget.hidden = false
    this.typeKeyTarget.setAttribute("aria-expanded", "true")
    this.typeInputTarget.focus()
  }

  typeClose(event) {
    event?.preventDefault()
    this.typeTarget.hidden = true
    this.typeInputTarget.value = ""
    this.typeKeyTarget.setAttribute("aria-expanded", "false")
    if (event) this.typeKeyTarget.focus()
  }

  typed(event) {
    event?.preventDefault()
    const text = this.typeInputTarget.value.trim().replace(/,/g, "")
    if (text === "") return
    if (!/^\d+(\.\d+)?$/.test(text)) { this.say("Enter a number like 12 or 2.5"); this.typeInputTarget.focus(); return }
    const value = parseFloat(text)
    if (value > this.limit) { this.say(this.maxTextValue); this.typeInputTarget.focus(); return }
    this.say("")
    const from = this.number ?? 0
    this.typeClose()
    this.change(value, "set", value - from)
    this.dispatch("typed")
  }

  // ---- the thumbwheel, dragged ---------------------------------------------------
  // One step for each rib that passes under the finger, rolled into the number as it turns and told to the page once,
  // when it's let go. A drag the browser takes over for scrolling counts nothing. Pointer only: −1, +1, ±10 and
  // typing do the same from the keyboard.
  wheelGrab(event) {
    if (event.button > 0) return
    event.currentTarget.setPointerCapture?.(event.pointerId)
    this.wheel = { x: event.clientX, steps: 0, from: this.number, rib: this.rib }
  }

  wheelDrag(event) {
    const wheel = this.wheel
    if (!wheel) return
    const moved = event.clientX - wheel.x
    const from = wheel.from ?? 0
    this.turnRibs(wheel.rib + moved, { dragging: true })
    const steps = Math.min(Math.max(Math.round(moved / RIB), -Math.ceil(from)), Math.floor(this.limit - from))
    if (steps === wheel.steps) return
    wheel.steps = steps
    this.drawNumber(steps === 0 ? wheel.from : Math.min(this.limit, Math.max(0, from + steps)))
    buzz()
  }

  wheelLetGo() {
    const wheel = this.wheel
    if (!wheel) return
    this.wheel = null
    this.rib = wheel.rib
    if (wheel.steps) this.step(wheel.steps, { quiet: true })
    else this.draw()
    this.turnRibs(this.rib)
  }

  wheelCancel() {
    if (!this.wheel) return
    this.wheel = null
    this.draw()
    this.turnRibs(this.rib)
  }

  // ---- drawing -------------------------------------------------------------------
  draw() { if (this.hasWheelsTarget) this.drawNumber(this.number) }

  drawNumber(value) {
    this.wheelsTarget.dataset.value = value === null ? "" : format(value)
    drawWheels(this.wheelsTarget, value ?? 0, format(value ?? 0), value !== null)
    takeOffAt(this.takeOffTargets, value)
  }

  turnRibs(px, { dragging = false } = {}) {
    if (!this.hasRibsTarget) return
    this.ribsTarget.classList.toggle("is-dragging", dragging)
    this.ribsTarget.style.setProperty("--ribs", `${px}px`)
  }

  // Read out once the tapping stops, not at every press.
  announceSoon() {
    clearTimeout(this.announceTimer)
    this.announceTimer = setTimeout(() => { if (this.hasAnnounceTarget) this.announceTarget.textContent = this.valueValue }, 600)
  }

  say(text) { if (this.hasNoteTarget) this.noteTarget.textContent = text || "" }
}
