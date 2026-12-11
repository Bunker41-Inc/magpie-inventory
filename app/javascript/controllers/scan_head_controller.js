import { Controller } from "@hotwired/stimulus"
import { normalizeFormat, DETECTOR_FORMATS } from "lib/barcode_formats"
import { scanFeedback } from "lib/feedback"
import { scanDetail } from "lib/scan_events"
import { appHas, webCameraInApp, webCameraRefused } from "lib/camera_choice"

// The scanner head (ADR-070): a window onto the camera behind a shutter, and a SCAN trigger. Nothing is read until the
// trigger is pulled, and one pull reads one code, so a camera pointed at a shelf never counts what drifts past it. It's
// the only camera scanner on the web (ADR-083): every screen that scans has one.
//
// The code goes out from the head as any scan does (scanner:scanned, bubbling up to the window), in the head's mode, and
// the screen that owns the head does what that mode does with it:
//   - counting ("count"): count-session counts it, offline too, on the counter (it moves to its item) or on the list
//     (it jumps to the line). It answers itself; the light only turns amber for a code kept to name later.
//   - everywhere else the page answers each read and the light waits for it ("<mode>:scan-result"): the Scan page
//     ("lookup", ADR-081), where lookup-scanner shows what the code is; choosing the item on the stock screens (ADR-082,
//     pick-scanner: their own mode, "adjust", "move", "use"…, or "choose" on one drawn offline); a purchase order's
//     serial numbers ("receive"); and a barcode box ("capture", capture-scanner), where the code is written into the box.
// A hand scanner's code, an older app's full-screen scanner's and one read from a photo go out from the head on screen
// the same way (via "hand" or "photo" instead of "head"), so they show on its tape too.
//
// Where the camera comes from (lib/camera_choice):
//   - the iPhone app (the "scan-head" bridge component): a native camera view laid over the window, read with
//     AVFoundation; the phone's side buttons pull the trigger. The page sends where the window is, in page pixels.
//   - a browser, the installed web app and the Android app: getUserMedia into the window, and the strip under the red
//     line read with BarcodeDetector where there is one, ZXing otherwise, with the camera's torch where it has one.
//   - an app build that can't do either: its full-screen native scanner in the same mode (the web view can't show a
//     camera in place): continuous for counting and receiving, one code otherwise.
// With no camera (refused, missing, not https) a photo of the code can be read instead.
const READ_FOR_MS = 2500 // a pull that finds nothing gives up after this
const FLASH_MS = 650 // how long a read stays green (or amber)
const DECODE_EVERY_MS = 90
const ANSWER_FOR_MS = 7000 // the light waits this long for the page's answer (the Scan page gives the server 5 s)
const CONTINUOUS = ["count", "receive"] // an older app's full-screen scanner keeps reading in these modes

// Every head on the page. The tab bar's Scan button and the app's Scan tab press SCAN on the one in view: the counter's
// while counting one at a time, the list's on the list (both are on a count's page, one of them hidden).
const heads = new Set()

function headToPull() {
  const shown = [...heads].filter(head => head.element.offsetParent)
  const inView = (head) => { const box = head.element.getBoundingClientRect(); return box.bottom > 0 && box.top < window.innerHeight }
  return shown.find(head => head.state !== "closed") || shown.find(inView) || shown[0]
}

function pullHeadInView() {
  const head = headToPull()
  if (!head) return false
  head.pull()
  return true
}

export default class extends Controller {
  static targets = ["window", "video", "trigger", "torch", "photo", "photoButton"]
  static values = { mode: { type: String, default: "count" }, openWith: String }

  connect() {
    this.set("closed")
    this.closeBound = () => this.close()
    this.hiddenBound = () => { if (document.hidden) this.close() }
    this.resultBound = (event) => this.result(event.detail || {})
    this.handedBound = (event) => this.handed(event)
    this.resultEvent = `${this.modeValue}:scan-result`
    document.addEventListener("turbo:before-visit", this.closeBound)
    document.addEventListener("turbo:before-cache", this.closeBound)
    document.addEventListener("visibilitychange", this.hiddenBound)
    window.addEventListener(this.resultEvent, this.resultBound)
    window.addEventListener("scanner:handed", this.handedBound)
    heads.add(this)
    window.MagpieScanHeadPull = pullHeadInView
    if (this.openWithValue && new URLSearchParams(window.location.search).has(this.openWithValue)) this.openWhenReady()
  }

  disconnect() {
    heads.delete(this)
    if (!heads.size) delete window.MagpieScanHeadPull
    clearTimeout(this.openTimer)
    this.close()
    document.removeEventListener("turbo:before-visit", this.closeBound)
    document.removeEventListener("turbo:before-cache", this.closeBound)
    document.removeEventListener("visibilitychange", this.hiddenBound)
    window.removeEventListener(this.resultEvent, this.resultBound)
    window.removeEventListener("scanner:handed", this.handedBound)
  }

  get native() { return window.MagpieNative?.scanHead }
  // An app that can't show a camera in the page can still scan full screen.
  get oldApp() { return !this.native && !!window.MagpieNative?.scan && !webCameraInApp() }
  // Counting answers a read itself (count-session); every other page tells the light what the code was.
  get answered() { return this.modeValue !== "count" }
  // What to do instead when the camera can't: count with +1, type the code on the Scan page, in a barcode box or the
  // serial numbers on an order, or search for the item.
  get otherwise() {
    const instead = { count: "tap +1 to count", lookup: "type the code below", capture: "type the code in the box",
                      receive: "type the serial numbers in" }[this.modeValue] || "search for it below"
    return { or: `or ${instead}`, instead: `${instead[0].toUpperCase()}${instead.slice(1)} instead` }
  }

  set(state) {
    const was = this.state
    this.state = state
    this.element.dataset.scan = state
    // count-session quietens Next while the scanner is open; a barcode box puts its scanner away when it closes.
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
    if (this.oldApp) return this.openFullScreen()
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

  // The app's own full-screen scanner. Its one code comes back as a hand scanner's does (scanner:external, then
  // scanner:handed), to this head even while it's put away; a continuous one's go straight to the page.
  openFullScreen() {
    this.askedApp = true
    window.MagpieNative.scan({ mode: this.modeValue, continuous: CONTINUOUS.includes(this.modeValue) })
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
    // A barcode box's scanner reads one code and puts itself away: amber when there wasn't one.
    if (this.modeValue === "capture") {
      this.set("unknown")
      scanFeedback(false, null)
      this.flash()
    } else {
      this.set("open")
    }
    this.say("Nothing read. Hold the red line across the barcode, then press SCAN again.")
  }

  read(code, symbology, handedIn = {}) {
    if (this.state !== "reading" || !code) return
    clearTimeout(this.readTimer)
    if (this.answered) {
      // The answer comes from the page (the server, the device's copy, the order's lines): the light waits for it.
      this.set("looking")
      this.code = code
      this.readTimer = setTimeout(() => { if (this.state === "looking") this.set("open") }, ANSWER_FOR_MS)
      this.send(code, symbology, "head", handedIn)
      return
    }
    this.set("read")
    this.send(code, symbology, "head", handedIn)
    // count-session has answered by now when it knew the code here: amber (and its own buzz) if it didn't count it.
    if (this.state === "read") scanFeedback(true, null)
    this.flash()
  }

  // Out from the head to the page: the window hears it (count-session, the stock screens' offline chooser), and so does
  // whatever the head is in (a barcode box).
  // One shape for every scan (lib/scan_events); a hand scanner's keeps the id it came with.
  send(code, symbology, via, handedIn = {}) {
    const source = handedIn.source || { head: "camera", photo: "photo", hand: "hand" }[via] || via
    this.element.dispatchEvent(new CustomEvent("scanner:scanned", { bubbles: true,
      detail: scanDetail({ ...handedIn, code, symbology: normalizeFormat(symbology), mode: this.modeValue, via, source }) }))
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

  // ---- codes that weren't read through the window ----------------------------------------------------------------

  // A hand scanner's code, or an older app's full-screen scanner's (scanner_controller), for this head's mode: shown
  // here, as if read. With the camera open the light answers it as it does a read; otherwise the page beeps.
  handed(event) {
    const { code, symbology, mode, id, at, deviceId, source } = event.detail || {}
    if (event.defaultPrevented || !code || mode !== this.modeValue) return
    if (!this.askedApp && !this.element.offsetParent) return
    event.preventDefault()
    this.askedApp = false
    const handedIn = { id, at, deviceId, source }
    if (this.state === "open") {
      this.reading()
      this.read(code, symbology, handedIn)
    } else {
      this.send(code, symbology, "hand", handedIn)
    }
  }

  // No camera: a photo of the code, taken or chosen, read the way the window is.
  choosePhoto() { this.photoTarget.click() }

  async readPhoto() {
    const file = this.photoTarget.files?.[0]
    if (!file) return
    this.photoTarget.value = ""
    this.say("Reading the photo…", true)
    const found = await this.decodePhoto(file)
    if (!found) {
      scanFeedback(false, null)
      this.say("No barcode found in that photo. Try a closer, sharper picture.")
      return
    }
    this.say("", true)
    this.send(found.code, found.format, "photo")
  }

  async decodePhoto(file) {
    this.detector ||= await this.makeDetector()
    if (!this.detector) return null
    let picture
    try { picture = await createImageBitmap(file) } catch { return null }
    const canvas = document.createElement("canvas")
    const drawing = canvas.getContext("2d", { willReadFrequently: true })
    // Big enough for a small code in a wide picture, then smaller, which some readers find easier.
    for (const most of [1600, 800]) {
      const scale = Math.min(1, most / Math.max(picture.width, picture.height))
      canvas.width = Math.round(picture.width * scale)
      canvas.height = Math.round(picture.height * scale)
      drawing.drawImage(picture, 0, 0, canvas.width, canvas.height)
      const found = await this.detector(canvas)
      if (found?.code) return found
    }
    return null
  }

  // The camera couldn't start: say why, and offer a photo instead.
  unavailable(message) {
    if (this.hasPhotoButtonTarget) this.photoButtonTarget.hidden = false
    this.set("closed")
    this.say(message)
  }

  // ---- the iPhone app's camera -------------------------------------------------------------------------------------

  // Where the window is on the page (not the screen): the native view scrolls with the page by itself.
  rect() {
    const box = this.windowTarget.getBoundingClientRect()
    return { x: box.left + window.scrollX, y: box.top + window.scrollY, width: box.width, height: box.height, radius: 24 }
  }

  // The window moves when what's above it changes (a longer item name, typing open), and grows as it opens: tell the
  // app. A hidden head (the counter on the list, the end of the count) closes the scanner.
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
        this.unavailable(error === "camera_denied"
          ? `Magpie isn't allowed to use the camera. Turn it on in Settings › Magpie, scan a photo, ${this.otherwise.or}.`
          : `The camera couldn't start. Scan a photo, ${this.otherwise.or}.`)
        break
    }
  }

  // ---- a browser's camera ------------------------------------------------------------------------------------------

  async startCamera() {
    if (!window.isSecureContext || !navigator.mediaDevices?.getUserMedia) {
      this.unavailable(`The camera needs a secure (https) connection here. Scan a photo, ${this.otherwise.or}.`)
      return
    }
    const session = this.session = (this.session || 0) + 1
    const asked = await this.cameraPermission() !== "granted"
    let stream
    try {
      stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: { ideal: "environment" }, width: { ideal: 1280 }, height: { ideal: 720 } }, audio: false
      })
    } catch (error) {
      if (session !== this.session) return
      // The Android app's web view, in a build that doesn't let the page have the camera: its own scanner instead.
      if (webCameraInApp() && window.MagpieNative?.scan) {
        webCameraRefused()
        this.set("closed")
        return this.openFullScreen()
      }
      const denied = error?.name === "NotAllowedError" || error?.name === "SecurityError"
      this.unavailable(denied ? `Camera access is blocked. Allow it in the browser's settings, scan a photo, ${this.otherwise.or}.`
        : `No camera was found. Scan a photo, ${this.otherwise.or}.`)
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
    if (asked) await this.freshPreview(session)
    if (session !== this.session) return
    if (this.hasPhotoButtonTarget) this.photoButtonTarget.hidden = true
    this.set("open")
    this.offerTorch()
    this.detector ||= await this.makeDetector()
  }

  // "granted", "prompt", "denied", or "unknown" where the browser can't say (then treated as just asked).
  async cameraPermission() {
    try { return (await navigator.permissions.query({ name: "camera" })).state } catch { return "unknown" }
  }

  // The installed web app on an iPhone: the first time camera access is allowed, the picture can stay black while the
  // camera runs underneath (reading still works) until the app is opened again. A new video element for the stream, once
  // the permission sheet has gone, shows it. Only after asking, so it never flickers otherwise.
  async freshPreview(session) {
    await new Promise(resolve => setTimeout(resolve, 150))
    if (session !== this.session || !this.stream) return
    const fresh = this.videoTarget.cloneNode(false)
    fresh.muted = true
    this.videoTarget.replaceWith(fresh)
    fresh.srcObject = this.stream
    await fresh.play().catch(() => {})
  }

  stopCamera() {
    this.session = (this.session || 0) + 1
    if (this.stream) this.stream.getTracks().forEach(track => track.stop())
    this.stream = null
    if (this.hasVideoTarget) this.videoTarget.srcObject = null
    if (this.hasTorchTarget) {
      this.torchTarget.hidden = true
      this.torchTarget.setAttribute("aria-pressed", "false")
    }
  }

  // The flashlight, where the browser can turn on the camera's (the iPhone app draws its own).
  offerTorch() {
    if (!this.hasTorchTarget) return
    const track = this.stream?.getVideoTracks?.()[0]
    this.torchTarget.hidden = !track?.getCapabilities?.().torch
  }

  async torch() {
    const track = this.stream?.getVideoTracks?.()[0]
    if (!track) return
    const on = this.torchTarget.getAttribute("aria-pressed") !== "true"
    try {
      await track.applyConstraints({ advanced: [{ torch: on }] })
      this.torchTarget.setAttribute("aria-pressed", String(on))
    } catch {
      this.torchTarget.hidden = true
    }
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
      // Not TRY_HARDER: about seven times slower per frame, enough to make the page stutter on a phone.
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
