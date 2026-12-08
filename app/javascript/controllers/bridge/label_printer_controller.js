import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { csrfToken } from "lib/http"
import { rasterize } from "lib/label_raster"
import { m110Job, M110, toBase64 } from "lib/printers/phomemo"

// Web half of the native "label-printer" component (ADR-063): prints labels on a Bluetooth label printer from the
// iPhone and iPad app. This page draws each label at the printer's resolution and builds its commands
// (lib/printers/phomemo.js); the app only finds the printer, remembers it and sends the bytes. Hidden unless the app
// supports the component, so the browser keeps the PDF.
//
// Contract (docs/NATIVE.md):
//   web → native  "print"   { model: "m110", label, total, writes: [{ data: base64, delay: ms }] }
//                           → reply { ok: true } or { ok: false, error: "what went wrong", cancelled? }
//   web → native  "forget"  {}  (choose another printer next time)
//   web → native  "pdf"     { name, data: base64 }  → shown in the system's preview, with Print and Share
//                           (a PDF loaded into the app's web view would leave the page behind it stuck)
export default class extends BridgeComponent {
  static component = "label-printer"
  static targets = ["panel", "button", "status"]

  connect() {
    super.connect()
    this.panelTarget.hidden = false
  }

  get form() { return this.element.closest("form") || this.element.querySelector("form") }

  // "Create printable PDF" in the app: fetched here and opened natively, the page staying as it is.
  async pdf(event) {
    event.preventDefault()
    if (this.busy) return
    this.busy = true
    this.say("Making the PDF…")
    try {
      const response = await fetch(this.form.action, {
        method: "POST", body: new FormData(this.form), credentials: "same-origin",
        headers: { Accept: "application/pdf", "X-CSRF-Token": csrfToken() }
      })
      if (!response.ok || !response.headers.get("Content-Type")?.includes("pdf")) throw new Error("Magpie couldn't make the PDF. Check what to label and try again.")
      const data = await blobToBase64(await response.blob())
      this.send("pdf", { name: `labels-${new Date().toISOString().slice(0, 10)}.pdf`, data }, () => this.say(""))
    } catch (error) {
      this.say(error.message)
    } finally {
      this.busy = false
    }
  }

  async print(event) {
    event.preventDefault()
    if (this.busy) return
    const form = this.form
    this.busy = true
    this.buttonTarget.disabled = true
    this.say("Getting the labels ready…")
    try {
      const response = await fetch(form.action, {
        method: "POST", body: new FormData(form), credentials: "same-origin",
        headers: { Accept: "application/json", "X-CSRF-Token": csrfToken() }
      })
      if (!response.ok) throw new Error("Magpie couldn't get the labels ready. Check what to label and try again.")
      const drawing = await response.json()
      const total = drawing.labels.length
      for (let i = 0; i < total; i++) {
        this.say(total > 1 ? `Printing label ${i + 1} of ${total}…` : "Printing…")
        const raster = rasterize(drawing.labels[i], { widthMm: drawing.width_mm, heightMm: drawing.height_mm, dotsPerMm: 8, maxWidthDots: M110.headDots })
        const writes = m110Job(raster).map(({ data, delay }) => ({ data: toBase64(data), delay }))
        const reply = await this.sendLabel({ model: "m110", label: i + 1, total, writes })
        if (!reply?.ok) {
          this.say(reply?.cancelled ? "" : `${reply?.error || "The printer didn't answer."}${i ? ` ${i} of ${total} printed.` : ""}`)
          return
        }
      }
      this.say(total === 1 ? "Printed." : `Printed ${total} labels.`)
    } catch (error) {
      this.say(error.message)
    } finally {
      this.busy = false
      this.buttonTarget.disabled = false
    }
  }

  forget(event) {
    event.preventDefault()
    this.send("forget", {})
    this.say("Next time you print, choose the printer again.")
  }

  sendLabel(data) {
    return new Promise(resolve => this.send("print", data, ({ data: reply }) => resolve(reply)))
  }

  say(text) { this.statusTarget.textContent = text }
}

function blobToBase64(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => resolve(String(reader.result).split(",")[1])
    reader.onerror = () => reject(reader.error)
    reader.readAsDataURL(blob)
  })
}
