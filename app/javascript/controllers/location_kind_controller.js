import { Controller } from "@hotwired/stimulus"

const MAX = 200 // Locations::NameList::MAX
const DASH = "\\s*[-\u2013\u2014]\\s*"
// Locations::NameList::RANGE: digits to digits with the same letters before both (A1-A12), or a letter to a letter (A-F).
const RANGE = new RegExp(`([A-Za-z]*)(\\d+)${DASH}\\1(\\d+)|([A-Za-z])${DASH}([A-Za-z])(?![A-Za-z0-9])`, "g")

// One line's names with its ranges spelled out, as Locations::NameList does: an array of parts, each a string or a
// list of choices (or, for a range too long to add, how many it has).
function parts(line) {
  const result = []
  let position = 0
  for (;;) {
    RANGE.lastIndex = position
    const match = RANGE.exec(line)
    if (!match) break
    const start = match.index
    const before = start > 0 ? line[start - 1] : ""
    if (match[2] ? /\d/.test(before) : /[A-Za-z0-9]/.test(before)) {
      result.push(line.slice(position, start + 1))
      position = start + 1
      continue
    }
    result.push(line.slice(position, start))
    const range = match[2] ? numbers(match[1], match[2], match[3]) : letters(match[4], match[5])
    result.push(range ?? match[0])
    position = start + match[0].length
  }
  result.push(line.slice(position))
  return result.filter(part => part !== "")
}

function numbers(prefix, from, to) {
  const first = parseInt(from, 10), last = parseInt(to, 10)
  if (first === last) return null
  if (Math.abs(last - first) >= MAX) return Math.abs(last - first) + 1
  const width = Math.max(0, ...[from, to].filter(n => n.length > 1 && n.startsWith("0")).map(n => n.length))
  const step = first < last ? 1 : -1
  const list = []
  for (let n = first; n !== last + step; n += step) list.push(`${prefix}${String(n).padStart(width, "0")}`)
  return list
}

function letters(from, to) {
  if (from === to || /[A-Z]/.test(from) !== /[A-Z]/.test(to)) return null
  const step = from < to ? 1 : -1
  const list = []
  for (let c = from.charCodeAt(0); c !== to.charCodeAt(0) + step; c += step) list.push(String.fromCharCode(c))
  return list
}

// Every name the box adds, or how many when that's more than can be added at once.
function expandNames(text) {
  const names = []
  for (const line of text.split("\n").map(l => l.trim().replace(/\s+/g, " ")).filter(Boolean)) {
    const lineParts = parts(line)
    const count = lineParts.reduce((total, part) => total * (typeof part === "number" ? part : Array.isArray(part) ? part.length : 1), 1)
    if (names.length + count > MAX) return { names: [], tooMany: names.length + count }
    let combos = [""]
    for (const part of lineParts) {
      const choices = Array.isArray(part) ? part : [part]
      combos = combos.flatMap(name => choices.map(choice => name + choice))
    }
    names.push(...combos)
  }
  return { names: [...new Set(names)], tooMany: 0 }
}

// The location form: picks the type from the name as it's typed ("Van 2" →
// Vehicle, "Walk-in cooler" → Room), with the same word lists as
// Location.guess_kind, until someone chooses a type themselves. Also lets the
// name be left empty when several names are given, one per line, and says what
// they'll add, ranges spelled out ("Bin 1-12" is twelve places).
export default class extends Controller {
  static targets = ["name", "names", "kind", "chosen", "preview"]
  static values = { hints: Array, fallback: String }

  connect() {
    if (this.hasNamesTarget && this.namesTarget.value.trim()) this.several()
  }

  guess() {
    if (this.chosenTarget.value) return
    const kind = this.kindFor(this.nameTarget.value)
    if (kind && this.kindTarget.value !== kind) this.kindTarget.value = kind
  }

  chosen() { this.chosenTarget.value = "1" }

  several() {
    const { names, tooMany } = expandNames(this.namesTarget.value)
    this.nameTarget.required = names.length === 0 && !tooMany
    if (!this.nameTarget.value.trim() && names.length && !this.chosenTarget.value) {
      const kind = this.kindFor(names[0])
      if (kind) this.kindTarget.value = kind
    }
    this.preview(names, tooMany)
  }

  preview(names, tooMany) {
    if (!this.hasPreviewTarget) return
    let text = ""
    if (tooMany) text = `That's ${tooMany.toLocaleString("en-CA")} places. Add up to ${MAX} at a time.`
    else if (names.length > 1) {
      const shown = names.length > 6 ? [...names.slice(0, 3), "…", names[names.length - 1]] : names
      text = `Adds ${names.length} places: ${shown.join(", ").replace(", …,", " …")}`
    }
    this.previewTarget.textContent = text
    this.previewTarget.hidden = !text
    this.previewTarget.classList.toggle("text-danger", Boolean(tooMany))
  }

  kindFor(name) {
    const words = name.toLowerCase().match(/[a-z][a-z-]*/g) || []
    if (!words.length) return null
    for (const [kind, hints] of this.hintsValue) {
      if (words.some(word => hints.includes(word))) return kind
    }
    return this.fallbackValue
  }
}
