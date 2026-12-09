import { el } from "lib/offline_count"

// The tape under a scanner head's window (ADR-081, ADR-082): what the last scan was, as a row. Its state colours its
// edge (.lookup-row in application.css): found is green; unknown, offline and invalid are amber; anything else plain.
// `icon(name)` gives an icon from the page (tapeIcons).

// A scan's answer as the Scan page and the stock screens show it: what it is, or that it's being looked up, or that
// it's nothing (with a way to make an item of it), or why it couldn't be looked up. An entry carries the code, its
// state and kind, and when found its name, a line under it, its picture, how many and where tapping it goes.
export function scanRow(entry, icon) {
  const iconName = { item: "package", unit: "package", location: "map-pin" }[entry.kind] ||
    { looking: "scan", unknown: "help", offline: "wifi-off", invalid: "alert" }[entry.state] || "package"
  const code = el("span", { class: "font-mono" }, entry.code)
  let name, detail
  switch (entry.state) {
    case "looking":
      name = code
      detail = "Looking it up…"
      break
    case "unknown":
      name = ["We don't recognize ", code]
      detail = entry.create ? el("a", { class: "lookup-create", href: entry.create }, "Create an item with this barcode") : "Nothing was changed."
      break
    case "offline":
    case "invalid":
      name = entry.name || code
      detail = entry.detail
      break
    default:
      name = entry.name
      detail = entry.detail
  }
  return tapeRow({ ...entry, iconName, name, detail }, icon)
}

// A row: a picture or an icon, a name and a line under it (text or nodes), and, when it leads somewhere, how many and
// a chevron.
export function tapeRow({ state, photo, iconName, name, detail, href, quantity }, icon) {
  const thumb = photo ? el("img", { class: "lookup-thumb", src: photo, alt: "" }) : el("span", { class: "lookup-thumb", "aria-hidden": "true" }, icon(iconName))
  const text = el("span", { class: "min-w-0" }, el("span", { class: "lookup-name" }, name), detail ? el("span", { class: "lookup-detail" }, detail) : null)
  if (!href) return el("li", { class: "lookup-row", "data-state": state }, el("div", { class: "lookup-main" }, thumb, text, el("span")))
  const [count, ...unit] = String(quantity || "").split(" ")
  const amount = quantity ? el("span", {}, count, unit.length ? [" ", el("small", {}, unit.join(" "))] : null) : null
  const end = el("span", { class: "lookup-qty" }, amount, icon("chevron-right"))
  return el("li", { class: "lookup-row", "data-state": state }, el("a", { class: "lookup-main", href }, thumb, text, end))
}

// What the tape says before anything is scanned.
export function tapeIdle(text) { return el("li", { class: "lookup-idle" }, text) }

// The icons a tape uses, from a <template> of [data-icon] spans (shared/_scan_head).
export function tapeIcons(template) {
  return (name) => template?.content.querySelector(`[data-icon="${name}"] svg`)?.cloneNode(true) || ""
}
