import BackgroundTasks
import Network
import OSLog
import UIKit

/// Triggers replay: connectivity regained, app foreground, backoff retries and BGAppRefreshTask.
@MainActor
final class SyncCoordinator {
    static let backgroundTaskIdentifier = "com.simpleworks.beans.sync"
    private static let log = Logger(subsystem: "com.simpleworks.beans", category: "sync")

    private let service: OfflineQueueService
    private let monitor = NWPathMonitor()
    private var wasSatisfied = false
    private var retryTask: Task<Void, Never>?
    var onAttention: (([AttentionEntry]) -> Void)?
    /// After each replay (the queue may be shorter): the widgets' count of changes waiting (ADR-059).
    var onReplayed: (() -> Void)?
    /// After a background refresh's replay: the widgets' numbers from the server.
    var onBackgroundRefresh: (() async -> Void)?

    init(service: OfflineQueueService) {
        self.service = service
    }

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            Task { @MainActor in
                guard let self else { return }
                let regained = satisfied && !self.wasSatisfied
                self.wasSatisfied = satisfied
                if regained { self.trigger() }
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.simpleworks.beans.path-monitor"))
    }

    /// Replay now. Safe to call any number of times; the service serializes runs.
    func trigger() {
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            guard let self else { return }
            let outcome = await self.runReplay()
            if case .failed(let delay) = outcome, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(delay))
                if !Task.isCancelled { self.trigger() }
            }
        }
    }

    @discardableResult
    func runReplay() async -> ReplayOutcome {
        let outcome = await service.replay()
        if case .completed(let attention) = outcome, !attention.isEmpty {
            onAttention?(attention)
        }
        onReplayed?()
        return outcome
    }

    // MARK: Background refresh

    func registerBackgroundTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.backgroundTaskIdentifier, using: .main) { [weak self] task in
            MainActor.assumeIsolated { self?.handle(task) }
        }
    }

    func scheduleBackgroundTask() {
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do { try BGTaskScheduler.shared.submit(request) }
        catch { Self.log.error("BG schedule failed: \(error.localizedDescription)") }
    }

    private func handle(_ task: BGTask) {
        scheduleBackgroundTask()
        let work = Task { [weak self] in
            guard let self else { task.setTaskCompleted(success: false); return }
            let outcome = await self.runReplay()
            await self.onBackgroundRefresh?()
            switch outcome {
            case .failed: task.setTaskCompleted(success: false)
            default: task.setTaskCompleted(success: true)
            }
        }
        task.expirationHandler = { work.cancel() }
    }
}
