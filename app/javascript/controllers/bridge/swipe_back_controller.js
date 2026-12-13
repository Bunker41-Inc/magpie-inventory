import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// On a control that's dragged sideways, the counter's thumbwheel ("swipe-back" component, ADR-094): since iOS 26 a
// swipe to the right anywhere on a screen goes back, which took over the drag. While one is on the page the iPhone
// app turns that swipe off for the screen; the swipe from the edge and the back button still go back. Like every
// bridge controller it loads only in an app that lists the component, so browsers and Android leave it alone.
let onPage = 0

export default class extends BridgeComponent {
  static component = "swipe-back"

  connect() {
    super.connect()
    if (onPage++ === 0) this.send("off")
  }

  disconnect() {
    if (--onPage === 0) this.send("on")
    super.disconnect()
  }
}
