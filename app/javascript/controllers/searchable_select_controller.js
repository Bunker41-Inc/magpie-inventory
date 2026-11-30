import { Controller } from "@hotwired/stimulus"
import { announce } from "lib/accessibility"

// A dropdown with many options (lib/long_selects attaches this) becomes a
// button that opens a searchable list: a popover under the field on wider
// screens, a full-screen sheet on phones. The native <select> stays in the
// form, hidden, as the source of truth: choosing sets its value and fires
// "input" and "change" on it, so forms, autosubmit and other controllers
// work unchanged. Its value set from code (select.value = …) shows too.
const ICONS = {
  search: '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>',
  check: '<path d="M20 6 9 17l-5-5"/>',
  x: '<path d="M18 6 6 18M6 6l12 12"/>'
}
const icon = (name, classes) =>
  `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="${classes}" aria-hidden="true">${ICONS[name]}</svg>`
// Case- and accent-insensitive, so "belanger" finds "Bélanger".
const fold = text => text.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase()
const native = {
  value: Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, "value"),
  selectedIndex: Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, "selectedIndex")
}
const phone = () => window.matchMedia("(width < 40rem)").matches
let sequence = 0

export default class extends Controller {
  connect() {
    const select = this.element
    this.uid = `select-search-${++sequence}`
    this.removeStale()
    this.labelText = this.findLabel()
    this.original = { tabindex: select.getAttribute("tabindex"), ariaHidden: select.getAttribute("aria-hidden") }
    this.build()

    select.classList.add("select-searchable")
    select.tabIndex = -1
    select.setAttribute("aria-hidden", "true")
    this.watchValue()

    this.sync = this.sync.bind(this)
    this.teardown = this.teardown.bind(this)
    this.redirectFocus = () => this.trigger.focus()
    this.onInvalid = this.invalid.bind(this)
    this.onReset = () => setTimeout(this.sync)
    select.addEventListener("change", this.sync)
    select.addEventListener("focus", this.redirectFocus)
    select.addEventListener("invalid", this.onInvalid)
    select.form?.addEventListener("reset", this.onReset)
    document.addEventListener("turbo:before-cache", this.teardown)
    this.observer = new MutationObserver(() => this.mirror())
    this.observer.observe(select, { attributes: true, attributeFilter: ["disabled", "hidden", "class", "aria-describedby", "aria-invalid"], childList: true, subtree: true, characterData: true })
    this.mirror()
  }

  disconnect() { this.teardown() }

  // Back to a plain select: before Turbo caches the page (so the snapshot
  // isn't saved with a picker in it) and when the select goes away.
  teardown() {
    if (!this.trigger) return
    const select = this.element
    this.observer?.disconnect()
    this.resized?.disconnect()
    this.unwatchPlacement()
    select.removeEventListener("change", this.sync)
    select.removeEventListener("focus", this.redirectFocus)
    select.removeEventListener("invalid", this.onInvalid)
    select.form?.removeEventListener("reset", this.onReset)
    document.removeEventListener("turbo:before-cache", this.teardown)
    delete select.value
    delete select.selectedIndex
    select.classList.remove("select-searchable")
    this.restoreAttribute("tabindex", this.original.tabindex)
    this.restoreAttribute("aria-hidden", this.original.ariaHidden)
    this.trigger.remove()
    this.pop.remove()
    this.error?.remove()
    this.trigger = null
  }

  // ---- building -----------------------------------------------------------

  build() {
    const select = this.element
    const trigger = document.createElement("button")
    trigger.type = "button"
    trigger.id = `${this.uid}-trigger`
    trigger.dataset.selectSearch = this.uid
    trigger.setAttribute("aria-haspopup", "dialog")
    trigger.setAttribute("aria-expanded", "false")
    // Read out as "Location: Heavy Diesel Stores › Aisle 08 › Shelf B"; the
    // visible text may be shortened to fit (fit()).
    trigger.innerHTML = '<span class="sr-only"></span><span class="block truncate" aria-hidden="true"></span>'
    trigger.addEventListener("keydown", event => this.triggerKey(event))
    select.after(trigger)
    this.resized = new ResizeObserver(() => this.fullText && this.fit())
    this.resized.observe(trigger)

    const pop = document.createElement("div")
    pop.id = `${this.uid}-pop`
    pop.className = "select-pop"
    pop.popover = "auto"
    pop.tabIndex = -1
    pop.setAttribute("role", "dialog")
    pop.setAttribute("aria-label", this.labelText)
    pop.innerHTML = `
      <div class="sm:hidden flex items-center justify-between gap-2 px-4 pt-3 pb-1">
        <p class="font-semibold text-[17px] truncate"></p>
        <button type="button" class="btn-icon btn-ghost -mr-2" aria-label="Close">${icon("x", "size-5")}</button>
      </div>
      <div class="relative p-2 border-b border-line">
        ${icon("search", "size-4 text-faint absolute left-5 top-1/2 -translate-y-1/2 pointer-events-none")}
        <input type="search" class="input pl-9" role="combobox" aria-autocomplete="list" aria-expanded="true"
               autocomplete="off" autocapitalize="none" spellcheck="false" enterkeyhint="done">
      </div>
      <ul role="listbox" class="flex-1 min-h-0 overflow-y-auto overscroll-contain py-1"></ul>
      <p class="px-4 py-3 text-[14px] text-muted" hidden>Nothing matches.</p>`
    pop.querySelector("p").textContent = this.labelText
    this.input = pop.querySelector("input")
    this.list = pop.querySelector("ul")
    this.empty = pop.querySelector("p[hidden]")
    this.list.id = `${this.uid}-list`
    this.list.setAttribute("aria-label", this.labelText)
    this.input.setAttribute("aria-controls", this.list.id)
    this.input.setAttribute("aria-label", `Search ${this.labelText}`)
    pop.querySelector("button").addEventListener("click", () => this.close(true))
    this.input.addEventListener("input", () => this.filter())
    this.input.addEventListener("keydown", event => this.inputKey(event))
    this.list.addEventListener("click", event => {
      const li = event.target.closest("[role=option]")
      if (li) this.choose(this.items[li.dataset.index])
    })
    // The search box is inside the form: keep its typing away from autosubmit and the like.
    for (const type of ["input", "change"]) pop.addEventListener(type, event => event.stopPropagation())
    pop.addEventListener("toggle", event => (event.newState === "open" ? this.opened() : this.closed()))
    pop.addEventListener("focusout", event => {
      if (pop.matches(":popover-open") && event.relatedTarget && !pop.contains(event.relatedTarget) && event.relatedTarget !== trigger) this.close(false)
    })
    // Inside a <label>, a tap in the list would also "click" the select: put the list after it.
    const label = select.closest("label")
    ;(label && label.contains(trigger) ? label : trigger).after(pop)
    trigger.popoverTargetElement = pop

    this.trigger = trigger
    this.pop = pop
  }

  removeStale() {
    const stale = this.element.nextElementSibling
    if (stale?.dataset?.selectSearch) {
      document.getElementById(`${stale.dataset.selectSearch}-pop`)?.remove()
      stale.remove()
    }
  }

  findLabel() {
    const select = this.element
    const label = select.labels?.[0]
    if (label) {
      const copy = label.cloneNode(true)
      copy.querySelectorAll("select, button, .select-pop, .field-error").forEach(node => node.remove())
      const text = copy.textContent.replace(/\s+/g, " ").trim()
      if (text) return text
    }
    const ids = select.getAttribute("aria-labelledby")
    if (ids) return ids.split(/\s+/).map(id => document.getElementById(id)?.textContent || "").join(" ").replace(/\s+/g, " ").trim()
    return select.getAttribute("aria-label") || select.title || "Choose"
  }

  // select.value = … and selectedIndex = … from other code update the button.
  watchValue() {
    const controller = this
    for (const name of ["value", "selectedIndex"]) {
      Object.defineProperty(this.element, name, {
        configurable: true,
        get() { return native[name].get.call(this) },
        set(value) { native[name].set.call(this, value); controller.sync() }
      })
    }
  }

  restoreAttribute(name, value) {
    if (value === null) this.element.removeAttribute(name)
    else this.element.setAttribute(name, value)
  }

  // ---- keeping the button in step with the select ---------------------------

  mirror() {
    if (!this.trigger) return
    const select = this.element
    const classes = [...select.classList].filter(name => name !== "select-searchable")
    this.trigger.className = [...classes, "select-trigger"].join(" ")
    this.trigger.disabled = select.disabled
    this.trigger.hidden = select.hidden
    const describedBy = [select.getAttribute("aria-describedby"), this.error && !this.error.hidden ? this.error.id : null].filter(Boolean).join(" ")
    if (describedBy) this.trigger.setAttribute("aria-describedby", describedBy)
    else this.trigger.removeAttribute("aria-describedby")
    if (select.getAttribute("aria-invalid") === "true" || (this.error && !this.error.hidden)) this.trigger.setAttribute("aria-invalid", "true")
    else this.trigger.removeAttribute("aria-invalid")
    this.sync()
    if (this.pop.matches(":popover-open")) { this.render(); this.filter() }
  }

  sync() {
    if (!this.trigger) return
    const option = this.element.selectedOptions[0]
    const text = option?.text.replace(/\s+/g, " ").trim()
    this.trigger.firstChild.textContent = `${this.labelText}: ${text || "nothing chosen"}`
    this.trigger.title = text || ""
    const shown = this.trigger.lastChild
    shown.classList.toggle("text-faint", !text)
    this.fullText = text || "Choose…"
    this.fit()
    if (option && option.value !== "") this.clearError()
  }

  // Locations read "Site › Aisle 08 › Shelf B": when that doesn't fit, drop
  // the start rather than the end, which is the part that tells them apart.
  fit() {
    const shown = this.trigger.lastChild
    shown.textContent = this.fullText
    const parts = this.fullText.split(" › ")
    while (parts.length > 1 && shown.scrollWidth > shown.clientWidth) {
      parts.shift()
      shown.textContent = `… › ${parts.join(" › ")}`
    }
  }

  // ---- opening and closing --------------------------------------------------

  triggerKey(event) {
    if (event.altKey && event.key === "ArrowDown" || event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      this.open()
    } else if (event.key.length === 1 && event.key !== " " && !event.ctrlKey && !event.metaKey && !event.altKey) {
      // Typing on the closed field starts a search, like typing on a select jumps to an option.
      event.preventDefault()
      this.pendingQuery = event.key
      this.open()
    }
  }

  open() { if (!this.pop.matches(":popover-open")) this.pop.showPopover() }

  close(returnFocus) {
    this.returnFocus = returnFocus
    if (this.pop.matches(":popover-open")) this.pop.hidePopover()
  }

  opened() {
    this.trigger.setAttribute("aria-expanded", "true")
    this.returnFocus = true
    this.render()
    this.input.value = this.pendingQuery || ""
    this.pendingQuery = null
    this.filter()
    this.place()
    this.watchPlacement()
    // A fine pointer types straight away; on a touch screen the keyboard would
    // cover half the list, so the search waits for a tap.
    if (window.matchMedia("(pointer: fine)").matches) this.input.focus({ preventScroll: true })
    else this.pop.focus({ preventScroll: true })
    this.list.querySelector("[aria-selected=true]")?.scrollIntoView({ block: "center" })
  }

  closed() {
    this.trigger.setAttribute("aria-expanded", "false")
    this.input.removeAttribute("aria-activedescendant")
    this.unwatchPlacement()
    const focusLost = this.pop.contains(document.activeElement) || document.activeElement === document.body
    if (this.returnFocus !== false && focusLost) this.trigger.focus({ preventScroll: true })
  }

  // Under the field (above it when there's more room there), as wide as the
  // field and at least 16rem. Phones get the full-screen sheet from the CSS.
  place() {
    const style = this.pop.style
    if (phone()) { style.cssText = ""; return }
    const box = this.trigger.getBoundingClientRect()
    const gap = 4
    const margin = 8
    const below = window.innerHeight - box.bottom - gap - margin
    const above = box.top - gap - margin
    const up = below < 240 && above > below
    const width = Math.min(Math.max(box.width, 256), window.innerWidth - margin * 2)
    style.width = `${width}px`
    style.left = `${Math.max(margin, Math.min(box.left, window.innerWidth - width - margin))}px`
    style.maxHeight = `${Math.min(384, up ? above : below)}px`
    style.top = up ? "auto" : `${box.bottom + gap}px`
    style.bottom = up ? `${window.innerHeight - box.top + gap}px` : "auto"
  }

  watchPlacement() {
    this.onMove = () => this.place()
    window.addEventListener("resize", this.onMove)
    window.addEventListener("scroll", this.onMove, true)
  }

  unwatchPlacement() {
    if (!this.onMove) return
    window.removeEventListener("resize", this.onMove)
    window.removeEventListener("scroll", this.onMove, true)
    this.onMove = null
  }

  // ---- the list -------------------------------------------------------------

  render() {
    const select = this.element
    const items = []
    const nodes = []
    const add = (option, group) => {
      const index = items.length
      const text = option.text.replace(/\s+/g, " ").trim()
      const li = document.createElement("li")
      li.id = `${this.uid}-${index}`
      li.dataset.index = index
      li.setAttribute("role", "option")
      li.setAttribute("aria-selected", "false")
      li.className = "flex items-center gap-2 px-4 sm:px-3 py-2 min-h-11 text-[15px] cursor-pointer hover:bg-hover aria-selected:bg-fill aria-disabled:text-faint aria-disabled:cursor-not-allowed"
      if (option.disabled) li.setAttribute("aria-disabled", "true")
      const current = option.selected
      li.innerHTML = `<span class="flex-1 min-w-0 break-words"></span>${icon("check", `size-4 shrink-0 text-accent-ink ${current ? "" : "invisible"}`)}`
      li.firstChild.textContent = text || "None"
      if (!text) li.firstChild.classList.add("text-muted")
      items.push({ option, li, group, current, disabled: option.disabled, search: fold(`${text} ${group?.label || ""}`) })
      nodes.push(li)
    }
    for (const child of select.children) {
      if (child.tagName === "OPTGROUP") {
        const header = document.createElement("li")
        header.setAttribute("role", "presentation")
        header.className = "px-4 sm:px-3 pt-3 pb-1 text-xs font-semibold uppercase tracking-wide text-muted"
        header.textContent = child.label
        const group = { label: child.label, header }
        nodes.push(header)
        for (const option of child.children) add(option, group)
      } else if (child.tagName === "OPTION" && child.disabled && /^[-–—\s]+$/.test(child.text)) {
        // A "-------------" divider (time zones put the common ones first) is a line, not a row.
        const line = document.createElement("li")
        line.setAttribute("role", "separator")
        line.className = "my-1 border-t border-line"
        line.dataset.divider = ""
        nodes.push(line)
      } else if (child.tagName === "OPTION") {
        add(child, null)
      }
    }
    this.items = items
    this.list.replaceChildren(...nodes)
    this.input.placeholder = `Search ${items.length.toLocaleString()} options`
  }

  filter() {
    const words = fold(this.input.value).split(/\s+/).filter(Boolean)
    const groups = new Map()
    let shown = 0
    for (const item of this.items) {
      const match = words.every(word => item.search.includes(word))
      item.li.hidden = !match
      if (match) shown++
      if (item.group) groups.set(item.group, groups.get(item.group) || match)
    }
    groups.forEach((visible, group) => { group.header.hidden = !visible })
    this.list.querySelectorAll("[data-divider]").forEach(line => { line.hidden = words.length > 0 })
    this.empty.hidden = shown > 0
    const visible = this.visible()
    this.activate(words.length ? visible[0] : (visible.find(item => item.current) || visible[0]))
    clearTimeout(this.announceTimer)
    if (words.length) this.announceTimer = setTimeout(() => announce(shown ? `${shown} ${shown === 1 ? "option" : "options"}` : "Nothing matches"), 400)
  }

  visible() { return this.items.filter(item => !item.li.hidden && !item.disabled) }

  activate(item) {
    for (const other of this.items) other.li.setAttribute("aria-selected", other === item ? "true" : "false")
    this.active = item
    if (item) {
      this.input.setAttribute("aria-activedescendant", item.li.id)
      item.li.scrollIntoView({ block: "nearest" })
    } else {
      this.input.removeAttribute("aria-activedescendant")
    }
  }

  inputKey(event) {
    const visible = this.visible()
    const at = visible.indexOf(this.active)
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      if (!visible.length) return
      const step = event.key === "ArrowDown" ? 1 : -1
      this.activate(visible[(at + step + visible.length) % visible.length])
    } else if (event.key === "Home" && event.ctrlKey || event.key === "PageUp") {
      event.preventDefault()
      this.activate(visible[0])
    } else if (event.key === "End" && event.ctrlKey || event.key === "PageDown") {
      event.preventDefault()
      this.activate(visible[visible.length - 1])
    } else if (event.key === "Enter") {
      // Never submits the form from the search box.
      event.preventDefault()
      if (this.active) this.choose(this.active)
    } else if (event.key === "Escape") {
      event.preventDefault()
      this.close(true)
    } else if (event.key === "Tab") {
      this.close(false)
    }
  }

  choose(item) {
    if (!item || item.disabled) return
    const select = this.element
    const changed = !item.option.selected
    item.option.selected = true
    this.sync()
    this.close(true)
    if (changed) {
      select.dispatchEvent(new Event("input", { bubbles: true }))
      select.dispatchEvent(new Event("change", { bubbles: true }))
    }
  }

  // ---- required --------------------------------------------------------------

  // The hidden select can't show the browser's "please choose" bubble, so the
  // field says it instead, and the first problem in the form gets the focus.
  invalid(event) {
    event.preventDefault()
    if (!this.error) {
      this.error = document.createElement("p")
      this.error.id = `${this.uid}-error`
      this.error.className = "field-error"
      this.error.textContent = "Choose one from the list."
      this.pop.after(this.error)
    }
    this.error.hidden = false
    this.mirror()
    const form = this.element.form
    const first = form && [...form.elements].find(element => element.tagName !== "FIELDSET" && element.matches(":invalid"))
    if (!form || first === this.element) this.trigger.focus()
  }

  clearError() {
    if (!this.error || this.error.hidden) return
    this.error.hidden = true
    this.mirror()
  }
}
