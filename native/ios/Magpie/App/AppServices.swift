import Foundation
import OSLog

/// Process-wide services. Bridge components are created by Hotwire Native, so they reach shared state here.
@MainActor
final class AppServices {
    static let shared = AppServices()

    let queue: OfflineQueueService
    let sync: SyncCoordinator

    private init() {
        let url = (try? QueueFileStore.defaultURL()) ?? FileManager.default.temporaryDirectory.appendingPathComponent("offline-queue.json")
        queue = OfflineQueueService(
            store: QueueFileStore(fileURL: url),
            secrets: KeychainSecretStore(service: "ca.bunker41.magpieinventory.offline-queue"),
            session: URLSession(configuration: .default),
            baseURL: AppConfig.baseURL
        )
        sync = SyncCoordinator(service: queue)
    }
}
