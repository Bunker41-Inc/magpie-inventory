import { Controller } from "@hotwired/stimulus"

// Type-ahead item picker (shared/_item_picker): a combobox over the item
// search, for forms where a select of every item can't scale (30,000 parts).
// The chosen item's id goes in a hidden field. Fires "item-picker:change"
// with the item's details, so forms can react (a PO line fills its pack).
// mode "add": choosing adds the item (event only) and clears the box.
export default class extends Controller {
  static targets = ["input", "value", "list", "status"]
  static values = { url: String, mode: { type: String, default: "choose" } }

  connect() {
    this.uid = `item-picker-${Math.random().toString(36).slice(2, 9)}`
    this.listTarget.id = `${this.uid}-list`
    this.inputTarget.setAttribute("aria-controls", this.listTarget.id)
    this.items = []
    this.active = -1
  }

  disconnect() { clearTimeout(this.timer) }

  search() {
    if (this.modeValue === "choose" && this.valueTarget.value) this.setValue(null)
    clearTimeout(this.timer)
    const query = this.inputTarget.value.trim()
    // Typed text that isn't a chosen item would be lost on save: say so.
    if (this.modeValue === "choose") this.inputTarget.setCustomValidity(query ? "Choose an item from the list." : "")
    if (query.length < 2) { this.close(); return }
    this.timer = setTimeout(() => this.fetch(query), 200)
  }

  async fetch(query) {
    const url = new URL(this.urlValue, window.location.href)
    url.searchParams.set("q", query)
    this.request?.abort()
    this.request = new AbortController()
    try {
      const response = await fetch(url, { headers: { Accept: "application/json" }, signal: this.request.signal })
      if (!response.ok) throw new Error(response.status)
      const { items, corrected, suggested } = await response.json()
      if (query !== this.inputTarget.value.trim()) return
      this.render(items, null, this.heading(query, corrected, suggested))
    } catch (error) {
      if (error.name !== "AbortError") this.render([], "Couldn't search right now. Check your connection.")
    }
  }

  // Nothing matched as typed: what was searched instead ("oil filter" for "oil filtr"), or the nearest names (Items::Search).
  heading(query, corrected, suggested) {
    if (corrected) return `No items match “${query}”. Showing “${corrected}”:`
    if (suggested) return `No items match “${query}”. Did you mean:`
    return null
  }

  render(items, message = null, heading = null) {
    this.items = items
    this.active = -1
    this.listTarget.replaceChildren(...items.map((item, i) => this.option(item, i)))
    if (heading && items.length) {
      const note = document.createElement("li")
      note.setAttribute("role", "presentation")
      note.className = "px-3 py-2 text-[13px] text-muted"
      note.textContent = heading
      this.listTarget.prepend(note)
    }
    if (!items.length) {
      const empty = document.createElement("li")
      empty.className = "px-3 py-2.5 text-[14px] text-muted"
      empty.textContent = message || "No items match. Try part of the name, a part number or a barcode."
      this.listTarget.append(empty)
    }
    const count = `${items.length === 30 ? "30 or more" : items.length} items. Use the arrow keys to choose.`
    this.announce(items.length ? (heading ? `${heading} ${count}` : count) : (message || "No items match."))
    this.open()
  }

  option(item, index) {
    const li = document.createElement("li")
    li.id = `${this.uid}-${index}`
    li.setAttribute("role", "option")
    li.setAttribute("aria-selected", "false")
    li.className = "px-3 py-2 min-h-11 cursor-pointer flex flex-col justify-center aria-selected:bg-fill hover:bg-hover"
    const name = document.createElement("span")
    name.className = "text-[14px] font-medium text-ink"
    name.textContent = item.name
    const meta = document.createElement("span")
    meta.className = "text-[13px] text-muted"
    meta.textContent = [item.sku, `${Number(item.quantity).toLocaleString()} ${item.unit} on hand`].filter(Boolean).join(" · ")
    li.append(name, meta)
    li.addEventListener("mousedown", event => { event.preventDefault(); this.choose(index) })
    return li
  }

  key(event) {
    const open = !this.listTarget.hidden && this.items.length
    if (event.key === "ArrowDown" && open) { event.preventDefault(); this.move(1) }
    else if (event.key === "ArrowUp" && open) { event.preventDefault(); this.move(-1) }
    else if (event.key === "Enter" && open) {
      event.preventDefault()
      this.choose(this.active >= 0 ? this.active : 0)
    } else if (event.key === "Escape" && !this.listTarget.hidden) { event.preventDefault(); this.close() }
  }

  move(step) {
    const options = this.listTarget.querySelectorAll("[role=option]")
    this.active = (this.active + step + options.length) % options.length
    options.forEach((o, i) => o.setAttribute("aria-selected", i === this.active ? "true" : "false"))
    const current = options[this.active]
    this.inputTarget.setAttribute("aria-activedescendant", current.id)
    current.scrollIntoView({ block: "nearest" })
  }

  choose(index) {
    const item = this.items[index]
    if (!item) return
    if (this.modeValue === "add") {
      this.inputTarget.value = ""
    } else {
      this.inputTarget.value = item.name
      this.setValue(item)
    }
    this.close()
    this.announce(`${item.name} chosen`)
    this.dispatch("change", { detail: { item } })
  }

  setValue(item) {
    this.valueTarget.value = item ? item.id : ""
    if (item) this.inputTarget.setCustomValidity("")
  }

  blur() { setTimeout(() => this.close(), 150) }

  open() {
    this.listTarget.hidden = false
    this.inputTarget.setAttribute("aria-expanded", "true")
  }

  close() {
    this.listTarget.hidden = true
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.inputTarget.removeAttribute("aria-activedescendant")
  }

  announce(text) { if (this.hasStatusTarget) this.statusTarget.textContent = text }
}
