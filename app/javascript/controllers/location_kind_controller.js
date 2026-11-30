import { Controller } from "@hotwired/stimulus"

// The location form: picks the type from the name as it's typed ("Van 2" →
// Vehicle, "Walk-in cooler" → Room), with the same word lists as
// Location.guess_kind, until someone chooses a type themselves. Also lets the
// name be left empty when several names are given, one per line.
export default class extends Controller {
  static targets = ["name", "names", "kind", "chosen"]
  static values = { hints: Array, fallback: String }

  guess() {
    if (this.chosenTarget.value) return
    const kind = this.kindFor(this.nameTarget.value)
    if (kind && this.kindTarget.value !== kind) this.kindTarget.value = kind
  }

  chosen() { this.chosenTarget.value = "1" }

  several() {
    const names = this.namesTarget.value.split("\n").map(name => name.trim()).filter(Boolean)
    this.nameTarget.required = names.length === 0
    if (!this.nameTarget.value.trim() && names.length && !this.chosenTarget.value) {
      const kind = this.kindFor(names[0])
      if (kind) this.kindTarget.value = kind
    }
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
