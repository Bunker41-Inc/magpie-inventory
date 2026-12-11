import { Controller } from "@hotwired/stimulus"
import { DEFAULTS, ENDINGS, LIMITS, loadSettings, saveSettings } from "lib/hand_scanner"

// Your account → Hand scanner (ADR-091): this device's settings for a scanner that types like a keyboard, and a test
// box that says what a scan came in as. keyboard_scanner_controller measures the test (data-hand-scan="test") and
// sends hand-scanner:tested with what it read.
export default class extends Controller {
  static targets = ["form", "test", "result", "saved"]

  connect() { this.fill(loadSettings()) }

  fill(settings) {
    for (const [name, value] of Object.entries(settings)) {
      const field = this.formTarget.elements[name]
      if (field) field.value = value
    }
  }

  save(event) {
    event.preventDefault()
    const values = Object.fromEntries(new FormData(this.formTarget))
    const saved = saveSettings(values)
    this.fill(saved)
    this.savedTarget.textContent = "Saved on this device."
  }

  reset() {
    this.fill(saveSettings(DEFAULTS))
    this.savedTarget.textContent = "Back to the usual settings."
  }

  tested(event) {
    const { raw, code, characters, average, ended, endingMatches, scan } = event.detail
    const settings = loadSettings()
    const shown = `“${code}”`
    const trimmed = raw !== code ? ` (${raw.length - code.length} characters of prefix or suffix taken off)` : ""
    const ending = ended ? ended : "a pause"
    let message
    if (scan) {
      message = `Read as a scan: ${shown}, ${code.length} characters${trimmed}, about ${average} ms apart, ending with ${ending}. This scanner works with Magpie.`
    } else if (average === null || characters < 2) {
      message = `Only ${characters} character${characters === 1 ? "" : "s"} came in. Scan a barcode with the cursor in the box.`
    } else if (average >= settings.gap) {
      const suggest = Math.min(LIMITS.gap[1], Math.ceil((average * 1.5) / 5) * 5)
      message = `That came in about ${average} ms apart, slower than ${settings.gap} ms, so it reads as typing. If it was your scanner, set Time between characters to ${suggest} and test again.`
    } else if (code.trim().length < settings.shortest) {
      message = `${shown} has ${code.trim().length} characters; codes need at least ${settings.shortest}. Lower Shortest code to take shorter ones.`
    } else if (!endingMatches) {
      message = `${shown} ended with ${ending}, but this device expects ${ENDINGS[settings.ending].label}. Choose ${ending === "a pause" ? "Nothing (a short pause)" : ended} under Each code ends with.`
    } else {
      message = `${shown} didn't read as a scan.`
    }
    this.resultTarget.textContent = message
    this.resultTarget.classList.toggle("text-success", scan)
    this.testTarget.value = ""
  }
}
