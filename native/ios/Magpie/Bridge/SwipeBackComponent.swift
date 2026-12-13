@preconcurrency import HotwireNative
import UIKit

/// web -> native "off" / "on". Since iOS 26 a swipe to the right anywhere on a screen goes back, and it took over the
/// counter's thumbwheel, which is dragged sideways, leaving the count mid-drag. While a page has a thumbwheel, its
/// screen turns that swipe off (MagpieWebViewController); the swipe from the left edge and the back button still go
/// back. See docs/NATIVE.md.
final class SwipeBackComponent: BridgeComponent {
    override class var name: String { "swipe-back" }

    override func onReceive(message: Message) {
        guard let screen = delegate?.destination as? MagpieWebViewController else { return }
        switch message.event {
        case "off": screen.swipesBackFromContent = false
        case "on": screen.swipesBackFromContent = true
        default: break
        }
    }
}
