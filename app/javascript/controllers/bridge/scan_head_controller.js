import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Web half of the native "scan-head" component (iOS): the counter's camera window, drawn natively over the page's
// window and read with AVFoundation, the side buttons as its trigger (ADR-070). Only connects in an app that registers
// the component; scan_head_controller.js uses the browser's camera everywhere else.
//
// Contract (see docs/NATIVE.md):
//   web → native  "open"     { x, y, width, height, radius }   the window, in page (document) pixels
//                 "move"     { x, y, width, height, radius }   it moved or changed size
//                 "trigger"  {}                                read one code (gives up after a few seconds)
//                 "close"    {}
//   native → web  replies to "open", one per event:
//                 { event: "ready" } | { event: "pressed" } (a side button or a tap on the window pulled the trigger)
//                 { event: "read", code, symbology } | { event: "miss" } | { event: "closed" } (its × was tapped)
//                 { event: "error", error: "camera_denied" | "unavailable" }
export default class extends BridgeComponent {
  static component = "scan-head"

  connect() {
    super.connect()
    window.MagpieNative ||= {}
    window.MagpieNative.scanHead = {
      open: (rect, handler) => this.send("open", rect, (message) => handler(message.data || {})),
      move: (rect) => this.send("move", rect),
      trigger: () => this.send("trigger", {}),
      close: () => this.send("close", {})
    }
  }

  disconnect() {
    if (window.MagpieNative?.scanHead) delete window.MagpieNative.scanHead
    super.disconnect()
  }
}
