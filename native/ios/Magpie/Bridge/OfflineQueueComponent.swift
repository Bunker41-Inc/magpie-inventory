@preconcurrency import HotwireNative
import UIKit

/// Durable native copy of offline operations. See docs/NATIVE.md "offline-queue".
final class OfflineQueueComponent: BridgeComponent {
    override class var name: String { "offline-queue" }

    private struct StatusReply: Encodable {
        let configured: Bool
        let organization: String?
        let pending: Int
    }

    private struct DeviceReply: Encodable {
        let deviceId: String
        let deviceName: String
        let platform = "ios"
        let appVersion: String
        enum CodingKeys: String, CodingKey {
            case deviceId = "device_id", deviceName = "device_name", platform, appVersion = "app_version"
        }
    }

    private struct EnqueueReply: Encodable {
        let id: String
        let status: String
    }

    override func onReceive(message: Message) {
        let services = AppServices.shared
        switch message.event {
        case "status":
            Task {
                let s = await services.queue.status()
                try? await reply(to: "status", with: StatusReply(configured: s.configured, organization: s.organization, pending: s.pending))
            }
        case "device":
            Task {
                let info = await services.queue.deviceInfo()
                let name = UIDevice.current.name
                try? await reply(to: "device", with: DeviceReply(deviceId: info.deviceId, deviceName: name, appVersion: AppConfig.appVersion))
            }
        case "configure":
            guard let config: QueueConfiguration = message.data() else { return }
            Task {
                try? await services.queue.configure(config)
                services.sync.trigger()
            }
        case "enqueue":
            guard let op: QueuedOperation = message.data() else { return }
            Task {
                do {
                    try await services.queue.enqueue(op)
                    try? await reply(to: "enqueue", with: EnqueueReply(id: op.id, status: "stored"))
                    services.sync.trigger()
                } catch {
                    // Not persisted: tell the web outbox so it keeps its own copy.
                    try? await reply(to: "enqueue", with: EnqueueReply(id: op.id, status: "error"))
                }
            }
        case "clear":
            Task { await services.queue.clear() }
        default:
            break
        }
    }
}
