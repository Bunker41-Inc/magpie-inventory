import { Controller } from "@hotwired/stimulus"
import { normalizeFormat, DETECTOR_FORMATS } from "lib/barcode_formats"
import { scanFeedback } from "lib/feedback"

// The counter's scanner head (ADR-070): a window onto the camera inside the hand tally clicker, behind a shutter, and
// a SCAN trigger. Nothing is read until the trigger is pulled, and one pull reads one code, so a camera pointed at a
// shelf never counts what drifts past it. The code goes out as any scan does (scanner:scanned, mode "count"), so
// count-session counts it, offline too, and moves the counter to its item.
//
// Everywhere else the page answers each read and the light waits for it ("<mode>:scan-result"): the Scan page (mode
// "lookup", ADR-081), where lookup-scanner shows what the code is, and the screens whose scans fill them in (ADR-082):
// pick-scanner chooses the item on the stock screens (their own mode: "adjust", "move", "use"…, or "choose" on one
// drawn offline), and receive adds a serial number to a line of a purchase order (mode "receive"). Opened from a Scan
// button, with the open-with parameter in the address (?open=1), its camera opens at once.
//
// Where the camera comes from:
//   - the iPhone app (the "scan-head" bridge component): a native camera view laid over the window, read with
//     AVFoundation; the phone's side buttons pull the trigger. The page sends where the window is, in page pixels.
//   - an app build without it: the full-screen native scanner in the same mode, as before (the web view can't show a
//     camera in place): continuous for counting and receiving, one code otherwise.
//   - a browser or the installed web app: getUserMedia into the window, and the strip under the red line read with
//     BarcodeDetector where there is one, ZXing otherwise.
const READ_FOR_MS = 2500 // a pull that finds nothing gives up after this
const FLASH_MS = 650 // how long a read stays green (or amber)
const DECODE_EVERY_MS = 90
const ANSWER_FOR_MS = 7000 // the light waits this long for the page's answer (the Scan page gives the server 5 s)
const CONTINUOUS = ["count", "receive"] // an older app's full-screen scanner keeps reading in these modes

// Whether the app lists a bridge component in its user agent, as the bridge itself decides.
const appHas = (component) => (navigator.userAgent.match(/bridge-components: \[(.*?)\]/)?.[1] || "").split(" ").includes(component)

export default class extends Controller {
  static targets = ["window", "video", "trigger"]
  static values = { mode: { type: String, default: "count" }, openWith: String }

  connect() {
    this.set("closed")
    this.closeBound = () => this.close()
    this.hiddenBound = () => { if (document.hidden) this.close() }
    this.resultBound = (event) => this.result(event.detail || {})
    this.resultEvent = `${this.modeValue}:scan-result`
    document.addEventListener("turbo:before-visit", this.closeBound)
    document.addEventListener("turbo:before-cache", this.closeBound)
    document.addEventListener("visibilitychange", this.hiddenBound)
    window.addEventListener(this.resultEvent, this.resultBound)
    // The tab bar's Scan button (and the app's Scan tab) pulls this trigger while it's on screen.
    this.pullBound = () => {
      if (!this.element.offsetParent) return false
      this.pull()
      return true
    }
    window.MagpieScanHeadPull = this.pullBound
    if (this.openWithValue && new URLSearchParams(window.location.search).has(this.openWithValue)) this.openWhenReady()
  }

  disconnect() {
    if (window.MagpieScanHeadPull === this.pullBound) delete window.MagpieScanHeadPull
    clearTimeout(this.openTimer)
    this.close()
    document.removeEventListener("turbo:before-visit", this.closeBound)
    document.removeEventListener("turbo:before-cache", this.closeBound)
    document.removeEventListener("visibilitychange", this.hiddenBound)
    window.removeEventListener(this.resultEvent, this.resultBound)
  }

  get native() { return window.MagpieNative?.scanHead }
  // An app without the scanner head can still scan full screen.
  get oldApp() { return !this.native && !!window.MagpieNative?.scan }
  // Counting answers a read itself (count-session); every other page tells the light what the code was.
  get answered() { return this.modeValue !== "count" }
  // What to do instead when the camera can't: count with +1, type the code on the Scan page or the serial numbers on
  // an order, or search for the item.
  get otherwise() {
    const instead = { count: "tap +1 to count", lookup: "type the code below", receive: "type the serial numbers in" }[this.modeValue] || "search for it below"
    return { or: `or ${instead}`, instead: `${instead[0].toUpperCase()}${instead.slice(1)} instead` }
  }

  set(state) {
    const was = this.state
    this.state = state
    this.element.dataset.scan = state
    // count-session quietens Next while the scanner is open.
    if (was === "opening" && state === "open") this.dispatch("opened")
    if (was && was !== "closed" && state === "closed") this.dispatch("closed")
  }

  say(message, ok = false) { this.dispatch("say", { detail: { message, ok } }) }

  // ---- opening and closing ---------------------------------------------------------------------------------------

  // Opened by a Scan button: at once, but in the app only once its half of the camera is there to ask. The bridge
  // components connect on their own, sometimes after this one; one that never comes leaves the browser's camera.
  openWhenReady(tries = 40) {
    clearTimeout(this.openTimer)
    const ready = !document.body.classList.contains("native") || (appHas("scan-head") ? this.native : window.MagpieNative?.scan)
    if (!ready && tries > 0) {
      this.openTimer = setTimeout(() => this.openWhenReady(tries - 1), 50)
      return
    }
    this.open()
  }

  open() {
    if (this.state !== "closed") return
    if (this.oldApp) return window.MagpieNative.scan({ mode: this.modeValue, continuous: CONTINUOUS.includes(this.modeValue) })
    this.set("opening")
    if (this.native) {
      this.element.dataset.scanNative = ""
      this.sent = null
      this.native.open(this.rect(), (event) => this.fromNative(event))
      this.follow()
    } else {
      this.startCamera()
    }
  }

  close() {
    if (this.state === "closed") return
    clearTimeout(this.readTimer)
    clearTimeout(this.flashTimer)
    clearTimeout(this.followTimer)
    if ("scanNative" in this.element.dataset) {
      delete this.element.dataset.scanNative
      this.native?.close()
    }
    this.stopCamera()
    this.set("closed")
  }

  // ---- the trigger -----------------------------------------------------------------------------------------------

  press(event) {
    if (event.button > 0) return
    this.pressedAt = Date.now()
    this.pull()
  }

  click() {
    if (this.pressedAt && Date.now() - this.pressedAt < 800) return
    this.pull()
  }

  pull() {
    if (this.state === "closed") return this.open()
    if (this.state === "opening") return
    if (this.native) this.native.trigger()
    this.reading()
    if (!this.native) this.decode()
  }

  reading() {
    this.set("reading")
    clearTimeout(this.flashTimer)
    clearTimeout(this.readTimer)
    this.readTimer = setTimeout(() => this.missed(), READ_FOR_MS)
  }

  missed() {
    if (this.state !== "reading") return
    this.set("open")
    this.say("Nothing read. Hold the red line across the barcode, then press SCAN again.")
  }

  read(code, symbology) {
    if (this.state !== "reading" || !code) return
    clearTimeout(this.readTimer)
    const scan = new CustomEvent("scanner:scanned", { detail: { code, symbology: normalizeFormat(symbology), mode: this.modeValue, via: "head" } })
    if (this.answered) {
      // The answer comes from the page (the server, the device's copy, the order's lines): the light waits for it.
      this.set("looking")
      this.code = code
      this.readTimer = setTimeout(() => { if (this.state === "looking") this.set("open") }, ANSWER_FOR_MS)
      window.dispatchEvent(scan)
      return
    }
    this.set("read")
    window.dispatchEvent(scan)
    // count-session has answered by now when it knew the code here: amber (and its own buzz) if it didn't count it.
    if (this.state === "read") scanFeedback(true, null)
    this.flash()
  }

  flash() {
    this.flashTimer = setTimeout(() => { if (["read", "unknown"].includes(this.state)) this.set("open") }, FLASH_MS)
  }

  // The page's answer. count-session's: a code that isn't in this count turns the light amber (it's kept as a found
  // code). Everyone else's, for the code read last: green when it's something (or went where it should), amber when it
  // isn't, with the beep or buzz.
  result({ known, code }) {
    if (this.answered) {
      if (this.state !== "looking" || (code && code !== this.code)) return
      clearTimeout(this.readTimer)
      this.set(known === false ? "unknown" : "read")
      scanFeedback(known !== false, null)
      this.flash()
      return
    }
    if (known === false && this.state === "read") this.set("unknown")
  }

  // ---- the iPhone app's camera -------------------------------------------------------------------------------------

  // Where the window is on the page (not the screen): the native view scrolls with the page by itself.
  rect() {
    const box = this.windowTarget.getBoundingClientRect()
    return { x: box.left + window.scrollX, y: box.top + window.scrollY, width: box.width, height: box.height, radius: 24 }
  }

  // The window moves when what's above it changes (a longer item name, typing open), and grows as it opens: tell the
  // app. A hidden counter (the list, the end of the count) closes the scanner.
  follow() {
    clearTimeout(this.followTimer)
    if (!("scanNative" in this.element.dataset)) return
    if (!this.windowTarget.offsetParent) return this.close()
    const rect = this.rect()
    const last = this.sent
    if (!last || ["x", "y", "width", "height"].some(key => Math.abs(rect[key] - last[key]) > 0.5)) {
      this.sent = rect
      if (last) this.native.move(rect)
    }
    this.followTimer = setTimeout(() => this.follow(), 100)
  }

  fromNative({ event, code, symbology, error }) {
    switch (event) {
      case "ready": if (this.state === "opening") this.set("open"); break
      // A side button pulled the trigger: the app is already reading; show it.
      case "pressed":
        if (this.state === "closed" || this.state === "opening") return
        this.triggerTarget.classList.add("is-pressed")
        setTimeout(() => this.triggerTarget.classList.remove("is-pressed"), 120)
        this.reading()
        break
      case "read": this.read(code, symbology); break
      case "miss": this.missed(); break
      case "closed": delete this.element.dataset.scanNative; this.close(); break
      case "error":
        delete this.element.dataset.scanNative
        this.close()
        this.say(error === "camera_denied"
          ? `Magpie isn't allowed to use the camera. Turn it on in Settings › Magpie, ${this.otherwise.or}.`
          : `The camera couldn't start. ${this.otherwise.instead}.`)
        break
    }
  }

  // ---- a browser's camera ------------------------------------------------------------------------------------------

  async startCamera() {
    if (!window.isSecureContext || !navigator.mediaDevices?.getUserMedia) {
      this.set("closed")
      this.say(`The camera needs a secure (https) connection here. ${this.otherwise.instead}.`)
      return
    }
    const session = this.session = (this.session || 0) + 1
    let stream
    try {
      stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: { ideal: "environment" }, width: { ideal: 1280 }, height: { ideal: 720 } }, audio: false
      })
    } catch (error) {
      if (session !== this.session) return
      this.set("closed")
      const denied = error?.name === "NotAllowedError" || error?.name === "SecurityError"
      this.say(denied ? `Camera access is blocked. Allow it in the browser's settings, ${this.otherwise.or}.`
        : `No camera was found. ${this.otherwise.instead}.`)
      return
    }
    if (session !== this.session || this.state !== "opening") {
      stream.getTracks().forEach(track => track.stop())
      return
    }
    this.stream = stream
    this.videoTarget.srcObject = stream
    await this.videoTarget.play().catch(() => {})
    if (session !== this.session) return
    this.set("open")
    this.detector ||= await this.makeDetector()
  }

  stopCamera() {
    this.session = (this.session || 0) + 1
    if (this.stream) this.stream.getTracks().forEach(track => track.stop())
    this.stream = null
    if (this.hasVideoTarget) this.videoTarget.srcObject = null
  }

  async makeDetector() {
    if ("BarcodeDetector" in window) {
      try {
        const supported = await window.BarcodeDetector.getSupportedFormats()
        const formats = DETECTOR_FORMATS.filter(format => supported.includes(format))
        if (formats.length) {
          const detector = new window.BarcodeDetector({ formats })
          return async (canvas) => {
            const [code] = await detector.detect(canvas)
            return code ? { code: code.rawValue, format: code.format } : null
          }
        }
      } catch {}
    }
    try {
      const { BrowserMultiFormatReader, BarcodeFormat } = await import("@zxing/browser")
      const reader = new BrowserMultiFormatReader()
      return async (canvas) => {
        try {
          const result = reader.decodeFromCanvas(canvas) // throws when there's no code in it
          const format = result.getBarcodeFormat?.()
          return { code: result.getText(), format: typeof format === "number" ? BarcodeFormat[format] : format }
        } catch { return null }
      }
    } catch (error) {
      console.error("[scan-head] no barcode reader", error)
      return null
    }
  }

  // Reads the strip under the red line until a code turns up or the pull gives up.
  async decode() {
    if (this.decoding) return
    this.decoding = true
    const session = this.session
    try {
      while (this.state === "reading" && session === this.session) {
        if (this.detector && this.videoReady()) {
          const found = await this.detector(this.strip())
          if (found?.code && this.state === "reading" && session === this.session) return this.read(found.code, found.format)
        }
        await new Promise(resolve => setTimeout(resolve, DECODE_EVERY_MS))
      }
    } finally {
      this.decoding = false
    }
  }

  videoReady() {
    const video = this.videoTarget
    return video.readyState >= 2 && video.videoWidth > 0 && video.videoHeight > 0
  }

  // What the window shows of the frame (it's cropped to fill, so the middle), a band 60% as tall around the line.
  strip() {
    const video = this.videoTarget
    const box = this.windowTarget.getBoundingClientRect()
    const scale = Math.max(box.width / video.videoWidth, box.height / video.videoHeight)
    const shownWidth = box.width / scale
    const band = (box.height / scale) * 0.6
    const canvas = this.canvas ||= document.createElement("canvas")
    const width = Math.round(Math.min(shownWidth, 1280))
    const height = Math.round(band * (width / shownWidth))
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width
      canvas.height = height
      this.drawing = canvas.getContext("2d", { willReadFrequently: true })
    }
    this.drawing.drawImage(video, (video.videoWidth - shownWidth) / 2, (video.videoHeight - band) / 2, shownWidth, band, 0, 0, width, height)
    return canvas
  }
}
