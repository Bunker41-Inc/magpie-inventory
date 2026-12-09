import { Controller } from "@hotwired/stimulus"
import { postJSON } from "lib/http"
import { scanFeedback } from "lib/feedback"
import { normalizeFormat, DETECTOR_FORMATS } from "lib/barcode_formats"
import { visitFromScript } from "lib/native_in_place"

// The full-screen camera scanner (the Scan sheet) for web, PWA and (as a fallback) native webviews.
//
// Modes that need a server answer (lookup, adjust, move, capture…) POST to the
// shared scan endpoint. The scan buttons that only look a code up (the tab bar's, Home's, Search's and the item
// list's) go to the Scan page instead,
// its camera opening (ADR-081), and on that page a lookup is shown there. Continuous modes (count, receive) emit a
// `scanner:scanned` event and keep the camera running so people can walk a
// warehouse scanning without reopening anything. "choose" emits one and
// closes: a screen drawn offline picks the item on the device.
//
// The screens whose scans fill them in (choosing the item on the stock screens, receiving serial numbers) have a
// scanner head of their own instead (ADR-082); the sheet still takes their hand scanners' codes and an older app's.
//
// The camera is always released on close, Turbo navigation, page hide and
// controller disconnect.
const CONTINUOUS_MODES = ["count", "receive"]
const DUPLICATE_WINDOW_MS = 1500

export default class extends Controller {
  static targets = ["dialog", "preview", "video", "status", "manual", "manualInput", "torch", "cameraSelect", "unknown", "unknownCode", "createLink", "result", "fileInput"]
  static values = { scanUrl: String, pageUrl: String }

  connect() {
    this.mode = "lookup"
    // The native apps hand codes in only once this is set: a `scanner:external`
    // sent before connect() would be lost.
    this.element.dataset.scannerReady = "true"
    this.stopBound = () => this.stop()
    document.addEventListener("turbo:before-visit", this.stopBound)
    document.addEventListener("turbo:before-cache", this.stopBound)
    // Leaving the app releases the camera; coming back to an open scanner
    // turns it on again rather than leaving a black preview.
    this.visibilityBound = () => {
      if (document.hidden) {
        this.resumeOnShow = this.running
        this.stop()
      } else if (this.resumeOnShow && this.dialogTarget.open) {
        this.resumeOnShow = false
        this.start(this.deviceId)
      }
    }
    document.addEventListener("visibilitychange", this.visibilityBound)
    this.externalScanBound = (event) => this.externalScan(event)
    window.addEventListener("scanner:external", this.externalScanBound)
  }

  disconnect() {
    delete this.element.dataset.scannerReady
    this.stop()
    document.removeEventListener("turbo:before-visit", this.stopBound)
    document.removeEventListener("turbo:before-cache", this.stopBound)
    document.removeEventListener("visibilitychange", this.visibilityBound)
    window.removeEventListener("scanner:external", this.externalScanBound)
  }

  // data-action="scanner#open" data-scanner-mode-param="lookup" data-scanner-target-param="#field"
  async open(event) {
    event?.preventDefault?.()
    // No mode given (the tab bar's Scan button): the page's own, so scanning
    // on a count counts and on a delivery receives, as a keyboard scanner does.
    const asked = event?.params?.mode
    this.mode = asked || document.querySelector("[data-scan-mode]")?.dataset.scanMode || "lookup"
    this.fieldSelector = event?.params?.target
    this.scanContext = event?.params?.context

    // A scanner head on screen reads it, so the Scan button pulls its trigger: the counter's while counting one at a
    // time (ADR-070), the Scan page's (ADR-081), and the one built into a stock screen or the receiving screen
    // (ADR-082) for the tab bar's button.
    if ((!asked || this.mode === "count") && window.MagpieScanHeadPull?.()) return

    // A Scan button with no mode (the tab bar's, Home's, Search's, the item list's) anywhere else: the Scan page, its
    // camera opening. Not in an app build that can't show
    // the camera in the page (no scan-head component): its full-screen scanner, as before.
    if (!asked && this.mode === "lookup" && this.hasPageUrlValue && (!window.MagpieNative?.scan || window.MagpieNative.scanHead)) {
      this.close()
      window.Turbo.visit(this.pageUrlValue)
      return
    }

    // Prefer the native scanner when running inside the iOS/Android app.
    if (window.MagpieNative?.scan) {
      this.close()
      window.MagpieNative.scan({ mode: this.mode, continuous: CONTINUOUS_MODES.includes(this.mode) })
      return
    }

    this.hideUnknown()
    this.previewTarget.hidden = false
    if (!this.dialogTarget.open) this.dialogTarget.showModal()
    this.setStatus("Starting camera…")
    await this.start()
  }

  close() {
    this.stop()
    if (this.dialogTarget.open) this.dialogTarget.close()
  }

  closed() { this.stop() }

  backdropClick(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  // ---- camera -------------------------------------------------------------

  async start(deviceId = null) {
    this.stop()
    this.deviceId = deviceId
    const session = this.session
    if (!window.isSecureContext) {
      this.cameraUnavailable("The camera needs a secure (https) connection. Type the code below instead.")
      return
    }
    if (!navigator.mediaDevices?.getUserMedia) {
      this.cameraUnavailable("This browser can't use the camera. Type the code below or upload a photo.")
      return
    }
    const video = deviceId ? { deviceId: { exact: deviceId } } : { facingMode: { ideal: "environment" } }
    const asked = await this.cameraPermission() !== "granted"
    let stream
    try {
      stream = await navigator.mediaDevices.getUserMedia({ video: { ...video, width: { ideal: 1280 }, height: { ideal: 720 } }, audio: false })
    } catch (error) {
      if (session !== this.session) return
      const denied = error?.name === "NotAllowedError" || error?.name === "SecurityError"
      this.cameraUnavailable(denied
        ? "Camera access is blocked. Allow camera access in your browser settings, or type the code below."
        : "No camera was found. Type the code below or upload a photo.")
      return
    }
    // Closed, or started again (another camera), while waiting for this one.
    if (session !== this.session || !this.dialogTarget.open) {
      stream.getTracks().forEach(track => track.stop())
      return
    }

    this.stream = stream
    this.videoTarget.srcObject = stream
    await this.videoTarget.play().catch(() => {})
    if (session !== this.session) return
    if (asked) await this.freshPreview(session)
    if (session !== this.session) return
    this.setupTorch()
    this.populateCameras()
    this.setStatus("Point the camera at a barcode or QR code")
    this.running = true

    if ("BarcodeDetector" in window && await this.detectorSupported()) {
      this.loop(session, () => this.detectWithDetector())
    } else if (await this.loadZXing()) {
      this.loop(session, () => this.detectWithZXing())
    }
  }

  // "granted", "prompt", "denied", or "unknown" where the browser can't say (then treated as just asked).
  async cameraPermission() {
    try { return (await navigator.permissions.query({ name: "camera" })).state } catch { return "unknown" }
  }

  // The installed web app on an iPhone: the first time camera access is allowed, the preview can stay black while the
  // camera runs underneath (scanning still reads it) until the app is opened again. A new video element for the
  // stream, once the permission sheet has gone, shows it. Only after asking, so it never flickers otherwise.
  async freshPreview(session) {
    await new Promise(resolve => setTimeout(resolve, 150))
    if (session !== this.session || !this.stream) return
    const fresh = this.videoTarget.cloneNode(false)
    fresh.muted = true
    this.videoTarget.replaceWith(fresh)
    fresh.srcObject = this.stream
    await fresh.play().catch(() => {})
  }

  stop() {
    this.running = false
    this.session = (this.session || 0) + 1 // ends any running scan loop
    clearTimeout(this.timer)
    this.timer = null
    if (this.stream) {
      this.stream.getTracks().forEach(track => track.stop())
      this.stream = null
    }
    if (this.hasVideoTarget) this.videoTarget.srcObject = null
  }

  async detectorSupported() {
    try {
      const formats = await window.BarcodeDetector.getSupportedFormats()
      const wanted = DETECTOR_FORMATS.filter(f => formats.includes(f))
      if (wanted.length === 0) return false
      this.detector = new window.BarcodeDetector({ formats: wanted })
      return true
    } catch { return false }
  }

  // Reads a frame about eight times a second until the scanner stops or starts
  // again. A frame that can't be read never stops the camera.
  loop(session, detect) {
    const tick = async () => {
      if (session !== this.session) return
      if (this.videoReady()) {
        try { await detect() } catch {}
      }
      if (session === this.session) this.timer = setTimeout(tick, 120)
    }
    tick()
  }

  // iPhone Safari can report a 0×0 video for a moment after play() resolves.
  videoReady() {
    const video = this.videoTarget
    return video.readyState >= 2 && video.videoWidth > 0 && video.videoHeight > 0
  }

  async detectWithDetector() {
    const codes = await this.detector.detect(this.videoTarget)
    if (codes.length > 0) this.detected(codes[0].rawValue, codes[0].format)
  }

  // ZXing (iPhone Safari, Firefox): we draw each frame ourselves rather than
  // hand ZXing the stream. ZXing sizes its canvas once, from the first frame,
  // so a 0×0 first frame threw, and on any error ZXing stops the camera: the
  // black preview that never scanned.
  detectWithZXing() {
    const video = this.videoTarget
    const canvas = this.canvas ||= document.createElement("canvas")
    if (canvas.width !== video.videoWidth || canvas.height !== video.videoHeight) {
      canvas.width = video.videoWidth
      canvas.height = video.videoHeight
      this.canvasContext = canvas.getContext("2d", { willReadFrequently: true })
    }
    this.canvasContext.drawImage(video, 0, 0, canvas.width, canvas.height)
    const result = this.reader.decodeFromCanvas(canvas) // throws when this frame has no code
    this.detected(result.getText(), this.zxingFormat(result))
  }

  async loadZXing() {
    try {
      // Not TRY_HARDER: about seven times slower per frame, enough to make the
      // page stutter on a phone. The default reads rows across the middle of
      // the frame, where the guide box is.
      const { BrowserMultiFormatReader, BarcodeFormat } = await import("@zxing/browser")
      this.reader ||= new BrowserMultiFormatReader()
      this.barcodeFormats = BarcodeFormat
      return true
    } catch (error) {
      console.error("[scanner] ZXing failed to load", error)
      this.setStatus("The scanner couldn't start. Type the code below instead.", true)
      return false
    }
  }

  zxingFormat(result) {
    const format = result.getBarcodeFormat?.()
    return typeof format === "number" ? this.barcodeFormats?.[format] : format
  }

  async setupTorch() {
    const track = this.stream?.getVideoTracks?.()[0]
    const capabilities = track?.getCapabilities?.() || {}
    this.torchOn = false
    if (this.hasTorchTarget) this.torchTarget.hidden = !capabilities.torch
  }

  async toggleTorch() {
    const track = this.stream?.getVideoTracks?.()[0]
    if (!track) return
    this.torchOn = !this.torchOn
    try {
      await track.applyConstraints({ advanced: [{ torch: this.torchOn }] })
      this.torchTarget.setAttribute("aria-pressed", String(this.torchOn))
    } catch { this.torchTarget.hidden = true }
  }

  async populateCameras() {
    if (!this.hasCameraSelectTarget) return
    try {
      const devices = (await navigator.mediaDevices.enumerateDevices()).filter(d => d.kind === "videoinput")
      const current = this.stream?.getVideoTracks?.()[0]?.getSettings?.().deviceId
      this.cameraSelectTarget.hidden = devices.length < 2
      this.cameraSelectTarget.innerHTML = ""
      devices.forEach((device, index) => {
        const option = document.createElement("option")
        option.value = device.deviceId
        option.textContent = device.label || `Camera ${index + 1}`
        option.selected = device.deviceId === current
        this.cameraSelectTarget.appendChild(option)
      })
    } catch {}
  }

  switchCamera() { this.start(this.cameraSelectTarget.value) }

  // Image upload fallback (works without camera permission).
  async decodeFile() {
    const file = this.fileInputTarget.files?.[0]
    if (!file) return
    this.setStatus("Reading photo…")
    const url = URL.createObjectURL(file)
    try {
      if (!await this.loadZXing()) return
      const result = await this.reader.decodeFromImageUrl(url)
      this.detected(result.getText(), this.zxingFormat(result))
    } catch {
      this.setStatus("No barcode found in that photo. Try a closer, sharper picture.", true)
      scanFeedback(false, this.resultTarget)
    } finally {
      URL.revokeObjectURL(url)
      this.fileInputTarget.value = ""
    }
  }

  // ---- results --------------------------------------------------------------

  submitManual(event) {
    event.preventDefault()
    const code = this.manualInputTarget.value.trim()
    if (!code) return
    this.manualInputTarget.value = ""
    this.detected(code, null, { manual: true })
  }

  // Codes from hardware (keyboard wedge) scanners or the native bridge.
  externalScan(event) {
    const { code, format, symbology, mode } = event.detail || {}
    if (!code) return
    if (mode) this.mode = mode
    this.detected(code, symbology || format, { external: true })
  }

  detected(rawValue, format, { manual = false, external = false } = {}) {
    const code = String(rawValue || "").trim()
    if (!code) return
    const now = Date.now()
    // Only the camera sees one barcode many times a second. A hardware scanner
    // or the native apps fire once per trigger pull (the native cameras
    // de-duplicate themselves), so scanning five identical items counts five.
    if (!manual && !external && this.lastCode === code && now - this.lastAt < DUPLICATE_WINDOW_MS) return
    this.lastCode = code
    this.lastAt = now
    const symbology = normalizeFormat(typeof format === "number" ? null : format)

    if (this.mode === "capture") {
      const field = this.fieldSelector && document.querySelector(this.fieldSelector)
      if (field) {
        field.value = code
        field.dispatchEvent(new Event("input", { bubbles: true }))
        field.dispatchEvent(new Event("change", { bubbles: true }))
      }
      scanFeedback(true, this.resultTarget)
      this.close()
      return
    }

    // Choosing an item on a screen drawn offline (ADR-049): the page finds it on the device. One code, no server.
    if (this.mode === "choose") {
      window.dispatchEvent(new CustomEvent("scanner:scanned", { detail: { code, symbology, mode: this.mode } }))
      scanFeedback(true, this.resultTarget)
      this.close()
      return
    }

    if (CONTINUOUS_MODES.includes(this.mode)) {
      // A hand scanner's code isn't tied to the Scan button pressed earlier: the page decides where it goes.
      const context = external ? null : this.scanContext
      window.dispatchEvent(new CustomEvent("scanner:scanned", { detail: { code, symbology, mode: this.mode, context } }))
      return
    }

    this.lookup(code, symbology)
  }

  async lookup(code, symbology) {
    // On the Scan page (ADR-081) the code is shown there and the scanner stays ready, rather than going to it.
    if (this.mode === "lookup" && !window.dispatchEvent(new CustomEvent("scanner:lookup", { cancelable: true, detail: { code, symbology } }))) {
      this.close()
      return
    }
    if (this.busy) return
    this.busy = true
    this.setStatus(`Looking up ${code}…`)
    try {
      const { ok, data } = await postJSON(this.scanUrlValue, { code, symbology, mode: this.mode })
      if (!ok || !data) throw new Error("scan failed")
      if (data.status === "found") {
        scanFeedback(true, this.resultTarget)
        this.close()
        if (data.next_url) visitFromScript(data.next_url)
      } else if (data.status === "unknown") {
        scanFeedback(false, this.resultTarget)
        this.showUnknown(code, data.next_url)
      } else {
        scanFeedback(false, this.resultTarget)
        this.setStatus(data.message || "That code couldn't be read.", true)
      }
    } catch {
      scanFeedback(false, this.resultTarget)
      this.setStatus(navigator.onLine ? "Something went wrong looking that up. Try again." : "You're offline — scanning to look up items needs a connection.", true)
    } finally {
      this.busy = false
    }
  }

  // Unknown code: never changes stock. Offer to create an item with it.
  showUnknown(code, createUrl) {
    // A code from the native scanner or a handheld one: there's no camera
    // here, so no empty camera box either.
    this.previewTarget.hidden = !this.running
    if (!this.dialogTarget.open) this.dialogTarget.showModal()
    this.setStatus("No match found")
    this.unknownTarget.hidden = false
    this.unknownCodeTarget.textContent = code
    if (createUrl) {
      this.createLinkTarget.href = createUrl
      this.createLinkTarget.hidden = false
    } else {
      this.createLinkTarget.hidden = true
    }
  }

  hideUnknown() {
    if (this.hasUnknownTarget) this.unknownTarget.hidden = true
  }

  scanAgain() {
    this.hideUnknown()
    this.lastCode = null
    if (this.running) {
      this.setStatus("Point the camera at a barcode or QR code")
    } else {
      // Reopen whichever scanner this is: the native one in the apps, or the camera.
      this.open({ params: { mode: this.mode, target: this.fieldSelector, context: this.scanContext } })
    }
  }

  // No camera to show: drop the empty viewfinder and put the cursor in the code box.
  cameraUnavailable(message) {
    this.setStatus(message, true)
    this.previewTarget.hidden = true
    this.manualInputTarget.focus()
  }

  setStatus(message, isError = false) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    this.statusTarget.classList.toggle("text-danger", isError)
  }
}
