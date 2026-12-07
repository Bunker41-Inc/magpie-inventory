import Foundation
import OSLog

/// Durable replay queue. Stores opaque operations and ships them to the server's
/// idempotent sync endpoint; the server decides every outcome.
actor OfflineQueueService {
    static let batchSize = 100
    private static let configKey = "queue-config"
    private static let deviceKey = "device-id"
    private static let log = Logger(subsystem: "com.simpleworks.beans", category: "offline-queue")

    private let store: QueueFileStore
    private let secrets: SecretStore
    private let session: URLSession
    private let baseURL: URL
    private let now: @Sendable () -> Date

    private var snapshot: QueueSnapshot
    private var isReplaying = false
    private var failureCount = 0
    /// Bumped by `clear()` so an in-flight replay never writes results into a wiped queue.
    private var generation = 0

    init(store: QueueFileStore, secrets: SecretStore, session: URLSession, baseURL: URL,
         now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.secrets = secrets
        self.session = session
        self.baseURL = baseURL
        self.now = now
        self.snapshot = store.load()
    }

    // MARK: Bridge-facing API

    func status() -> QueueStatus {
        let config = loadConfiguration()
        // A revoked token reports "not configured" so the web view fetches and configures a fresh one.
        return QueueStatus(configured: config != nil && !snapshot.signInRequired,
                           organization: config?.organization,
                           pending: snapshot.operations.count)
    }

    func deviceInfo() -> DeviceInfo {
        if let data = secrets.read(Self.deviceKey), let id = String(data: data, encoding: .utf8), !id.isEmpty {
            return DeviceInfo(deviceId: id)
        }
        let id = UUID().uuidString.lowercased()
        try? secrets.write(Data(id.utf8), for: Self.deviceKey)
        return DeviceInfo(deviceId: id)
    }

    func configure(_ configuration: QueueConfiguration) throws {
        let data = try JSONEncoder().encode(configuration)
        try secrets.write(data, for: Self.configKey)
        snapshot.signInRequired = false
        failureCount = 0
        try store.save(snapshot)
    }

    /// Persists the operation. Duplicate ids are ignored (the id is the server idempotency key).
    func enqueue(_ operation: QueuedOperation) throws {
        guard !snapshot.operations.contains(where: { $0.id == operation.id }) else { return }
        var updated = snapshot
        updated.operations.append(operation)
        try store.save(updated)
        snapshot = updated
    }

    /// Sign-out / account switch: the only path that drops operations without a server outcome.
    func clear() {
        generation += 1
        snapshot = QueueSnapshot()
        failureCount = 0
        secrets.delete(Self.configKey)
        store.wipe()
    }

    // MARK: Inspection

    func pendingOperations() -> [QueuedOperation] {
        Self.ordered(snapshot.operations)
    }

    func attentionLog() -> [AttentionEntry] { snapshot.attention }

    func dismissAttention() {
        snapshot.attention = []
        try? store.save(snapshot)
    }

    var signInRequired: Bool { snapshot.signInRequired }

    // MARK: Replay

    func replay() async -> ReplayOutcome {
        guard !isReplaying else { return .alreadyRunning }
        guard let config = loadConfiguration() else { return .notConfigured }
        if snapshot.signInRequired { return .signInRequired }
        let toSend = Self.ordered(snapshot.operations)
        guard !toSend.isEmpty else { return .nothingToSend }

        isReplaying = true
        defer { isReplaying = false }
        let startedGeneration = generation
        var newAttention: [AttentionEntry] = []

        for start in stride(from: 0, to: toSend.count, by: Self.batchSize) {
            let batch = Array(toSend[start..<min(start + Self.batchSize, toSend.count)])
            do {
                let results = try await post(batch, config: config)
                guard generation == startedGeneration else { return .nothingToSend }
                newAttention += apply(results, to: batch)
                try store.save(snapshot)
            } catch SyncError.unauthorized {
                guard generation == startedGeneration else { return .nothingToSend }
                snapshot.signInRequired = true
                try? store.save(snapshot)
                return .signInRequired
            } catch {
                guard generation == startedGeneration else { return .nothingToSend }
                failureCount += 1
                Self.log.error("Replay failed: \(error.localizedDescription)")
                return .failed(retryAfter: Self.backoffDelay(failures: failureCount))
            }
        }
        failureCount = 0
        return .completed(attention: newAttention)
    }

    private func apply(_ results: [SyncResult], to batch: [QueuedOperation]) -> [AttentionEntry] {
        var entries: [AttentionEntry] = []
        let byId = Dictionary(batch.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var removed = Set<String>()
        for result in results {
            guard let op = byId[result.id] else { continue }
            switch result.status {
            case "applied":
                removed.insert(op.id)
            case "conflict", "rejected":
                removed.insert(op.id)
                entries.append(AttentionEntry(id: op.id, type: op.type, status: result.status,
                                              message: result.message ?? "The server did not apply this change.",
                                              occurredAt: now()))
            default:
                break // unknown outcome: keep the operation
            }
        }
        snapshot.operations.removeAll { removed.contains($0.id) }
        snapshot.attention = Array((snapshot.attention + entries).suffix(50))
        return entries
    }

    // MARK: Networking

    private enum SyncError: Error { case unauthorized, http(Int), malformed }

    private struct RequestBody: Encodable {
        let mutations: [QueuedOperation]
        let sentAt: String
        enum CodingKeys: String, CodingKey { case mutations; case sentAt = "sent_at" }
    }

    private func post(_ batch: [QueuedOperation], config: QueueConfiguration) async throws -> [SyncResult] {
        var request = URLRequest(url: try Self.endpoint(baseURL: baseURL, apiBase: config.apiBase))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer \(config.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(RequestBody(mutations: batch, sentAt: Self.timestamp(now())))

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.malformed }
        if http.statusCode == 401 { throw SyncError.unauthorized }
        guard (200..<300).contains(http.statusCode) else { throw SyncError.http(http.statusCode) }
        do {
            return try JSONDecoder().decode(SyncResponse.self, from: data).results
        } catch {
            throw SyncError.malformed
        }
    }

    // MARK: Widgets

    /// The widgets' numbers (`GET <api base>/summary`, ADR-059) with this device's token, or nil when the device isn't
    /// set up or needs signing in again. Doesn't touch the queue.
    func fetchSummary() async throws -> Data? {
        guard let config = loadConfiguration(), !snapshot.signInRequired else { return nil }
        var request = URLRequest(url: try Self.endpoint(baseURL: baseURL, apiBase: config.apiBase, path: "summary"))
        request.timeoutInterval = 20
        request.setValue("Bearer \(config.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.malformed }
        if http.statusCode == 401 { throw SyncError.unauthorized }
        guard (200..<300).contains(http.statusCode) else { throw SyncError.http(http.statusCode) }
        return data
    }

    // MARK: Pure helpers

    static func endpoint(baseURL: URL, apiBase: String, path resource: String = "sync/mutations") throws -> URL {
        let path = apiBase.hasSuffix("/") ? String(apiBase.dropLast()) : apiBase
        let string = (path.hasPrefix("http://") || path.hasPrefix("https://"))
            ? path + "/" + resource
            : baseURL.absoluteString.trimmingSuffix("/") + (path.hasPrefix("/") ? path : "/" + path) + "/" + resource
        guard let url = URL(string: string) else { throw SyncError.malformed }
        return url
    }

    /// Stable sort by `recorded_at`; unparseable timestamps keep insertion order relative to each other.
    static func ordered(_ operations: [QueuedOperation]) -> [QueuedOperation] {
        operations.enumerated().sorted { lhs, rhs in
            switch (parseTimestamp(lhs.element.recordedAt), parseTimestamp(rhs.element.recordedAt)) {
            case let (l?, r?) where l != r: return l < r
            default: return lhs.offset < rhs.offset
            }
        }.map(\.element)
    }

    static func backoffDelay(failures: Int) -> TimeInterval {
        guard failures > 0 else { return 0 }
        return min(300, 5 * pow(2, Double(min(failures - 1, 10))))
    }

    static func parseTimestamp(_ string: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }

    static func timestamp(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date)
    }

    private func loadConfiguration() -> QueueConfiguration? {
        guard let data = secrets.read(Self.configKey) else { return nil }
        return try? JSONDecoder().decode(QueueConfiguration.self, from: data)
    }
}

private struct SyncResponse: Decodable {
    let results: [SyncResult]
}

private struct SyncResult: Decodable {
    let id: String
    let status: String
    let message: String?

    private enum CodingKeys: String, CodingKey { case id, status, message, error, reason }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        status = try c.decode(String.self, forKey: .status)
        message = try c.decodeIfPresent(String.self, forKey: .message)
            ?? c.decodeIfPresent(String.self, forKey: .error)
            ?? c.decodeIfPresent(String.self, forKey: .reason)
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}
