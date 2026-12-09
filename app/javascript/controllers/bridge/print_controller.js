import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Print in the iPhone, iPad and Android apps ("print" component, docs/NATIVE.md): window.print() does nothing in the
// app's web view, so the app opens the system print sheet for the page, with its print styles. The button starts hidden
// in the app (shared/_print_button) and shows only here, when the app supports the component; an older app keeps it
// hidden.
//
//   web → native "print" { title }
export default class extends BridgeComponent {
  static component = "print"

  connect() {
    super.connect()
    this.element.hidden = false
  }

  print() {
    this.send("print", { title: document.title })
  }
}
