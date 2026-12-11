import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { scanDetail } from "lib/scan_events"

// Web half of the native "barcode-scanner" component (VisionKit/AVFoundation
// on iOS, ML Kit + CameraX on Android). Only connects inside the native apps
// that register the component; everywhere else the web scanner is used.
//
// Contract (see docs/NATIVE.md):
//   web → native  "scan"  { mode, continuous, title }
//   native → web  reply   { code, symbology }            (one per scan)
//                 reply   { cancelled: true }             (user closed the scanner)
//                 reply   { error: "camera_denied" | "unavailable" }
export default class extends BridgeComponent {
  static component = "barcode-scanner"

  connect() {
    super.connect()
    window.MagpieNative ||= {}
    window.MagpieNative.scan = (options) => this.scan(options)
  }

  disconnect() {
    if (window.MagpieNative?.scan) delete window.MagpieNative.scan
    super.disconnect()
  }

  scan({ mode = "lookup", continuous = false } = {}) {
    this.send("scan", { mode, continuous, title: continuous ? "Scan to count" : "Scan" }, (message) => {
      const { code, symbology, cancelled, error } = message.data || {}
      if (cancelled) return
      if (error) {
        window.dispatchEvent(new CustomEvent("scanner:native-error", { detail: { error } }))
        return
      }
      if (!code) return
      // Same normalized result the web scanner produces; workflows don't care where it came from.
      const event = continuous ? "scanner:scanned" : "scanner:external"
      window.dispatchEvent(new CustomEvent(event, { detail: scanDetail({ code, symbology, mode, source: "native" }) }))
    })
  }
}
