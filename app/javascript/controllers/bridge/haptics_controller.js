import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Native haptics ("haptics" component): web → native "feedback" { style: "success" | "error" | "light" }.
export default class extends BridgeComponent {
  static component = "haptics"

  connect() {
    super.connect()
    window.MagpieNative ||= {}
    window.MagpieNative.haptic = (style) => this.send("feedback", { style })
  }

  disconnect() {
    if (window.MagpieNative?.haptic) delete window.MagpieNative.haptic
    super.disconnect()
  }
}
