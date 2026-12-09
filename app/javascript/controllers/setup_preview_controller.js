import { Controller } from "@hotwired/stimulus"

// The setup screen's example places, in the business's own words as its name is typed and its type chosen:
// "Bean There Café › Back room, Fridge, Freezer and Front counter" (Organizations::Presets.starting_places_hint).
export default class extends Controller {
  static targets = ["name", "hint"]
  static values = { previews: Object, placeholder: String }

  connect() { this.update() }

  update() {
    const name = this.nameTarget.value.trim() || this.placeholderValue
    const kind = this.element.querySelector("input[name='organization[use_case]']:checked")?.value
    const hint = this.previewsValue[kind]
    if (hint) this.hintTargets.forEach(target => { target.textContent = hint.replaceAll("%{name}", name) })
  }
}
