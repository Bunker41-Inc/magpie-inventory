@preconcurrency import HotwireNative
import UIKit

/// web -> native "feedback" { style: "success" | "error" | "light" }
final class HapticsComponent: BridgeComponent {
    override class var name: String { "haptics" }

    private struct FeedbackData: Decodable { let style: String }

    override func onReceive(message: Message) {
        guard message.event == "feedback", let data: FeedbackData = message.data() else { return }
        switch data.style {
        case "success": UINotificationFeedbackGenerator().notificationOccurred(.success)
        case "error": UINotificationFeedbackGenerator().notificationOccurred(.error)
        case "light": UIImpactFeedbackGenerator(style: .light).impactOccurred()
        default: break
        }
    }
}
