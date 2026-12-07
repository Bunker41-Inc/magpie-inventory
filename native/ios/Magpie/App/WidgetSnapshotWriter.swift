import Foundation
import OSLog
import WidgetKit

/// Keeps the widgets' snapshot (ADR-059, `Shared/WidgetSnapshot.swift`) and asks WidgetKit to draw them again.
/// The server's numbers come on opening the app, after a background refresh and once a device token is set up; the
/// count of changes waiting comes from the offline queue whenever it changes. Signing out wipes it.
@MainActor
final class WidgetSnapshotWriter {
    static let shared = WidgetSnapshotWriter(queue: AppServices.shared.queue)

    /// Opening the app again soon after doesn't fetch again.
    static let minimumInterval: TimeInterval = 120
    private static let log = Logger(subsystem: "com.simpleworks.beans", category: "widgets")

    private let queue: OfflineQueueService
    private let url: URL?
    private let baseURL: URL
    private let reload: () -> Void
    private var lastFetch: Date?

    init(queue: OfflineQueueService, url: URL? = WidgetStore.defaultURL, baseURL: URL = AppConfig.baseURL,
         reload: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
        self.queue = queue
        self.url = url
        self.baseURL = baseURL
        self.reload = reload
    }

    /// The server's numbers and the queue's count. A device that isn't set up (or must sign in again) shows the
    /// signed-out widgets; a failed fetch keeps the last numbers, with their time.
    func refresh(force: Bool = false) async {
        if !force, let lastFetch, Date().timeIntervalSince(lastFetch) < Self.minimumInterval { return await updatePending() }
        let status = await queue.status()
        guard status.configured else { return save(.signedOut) }
        do {
            guard let data = try await queue.fetchSummary() else { return save(.signedOut) }
            var snapshot = try SummaryResponse.decode(data).snapshot(baseURL: baseURL, now: Date())
            snapshot.pending = status.pending
            lastFetch = Date()
            save(snapshot)
        } catch {
            Self.log.error("Widget summary failed: \(error.localizedDescription)")
            await updatePending()
        }
    }

    /// Only the count of changes waiting, from the queue (no network).
    func updatePending() async {
        let pending = await queue.status().pending
        var snapshot = WidgetStore.read(from: url)
        guard snapshot.signedIn, snapshot.pending != pending else { return }
        snapshot.pending = pending
        save(snapshot)
    }

    func signedOut() {
        lastFetch = nil
        save(.signedOut)
    }

    private func save(_ snapshot: WidgetSnapshot) {
        do { try WidgetStore.write(snapshot, to: url) } catch { Self.log.error("Widget snapshot not saved: \(error.localizedDescription)") }
        reload()
    }
}

/// `GET /api/v1/summary` (Api::V1::SummaryController), as the widgets keep it.
struct SummaryResponse: Decodable, Equatable {
    struct Organization: Decodable, Equatable { let slug: String; let name: String }
    struct Health: Decodable, Equatable {
        let healthy, low, out, noMinimum, total, healthyPercent, atRiskPercent: Int
    }
    struct Item: Decodable, Equatable {
        let id: Int
        let name: String
        let status: String
        let quantityOnHand: String
        let unit: String?
    }

    let organization: Organization
    let health: Health
    let runningLow: [Item]

    static func decode(_ data: Data) throws -> SummaryResponse {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(SummaryResponse.self, from: data)
    }

    func snapshot(baseURL: URL, now: Date) -> WidgetSnapshot {
        let slug = organization.slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? organization.slug
        return WidgetSnapshot(
            signedIn: true,
            organizationName: organization.name,
            organizationURL: baseURL.absoluteString.replacingOccurrences(of: "/+$", with: "", options: .regularExpression) + "/o/" + slug,
            health: .init(healthy: health.healthy, low: health.low, out: health.out, noMinimum: health.noMinimum,
                          total: health.total, healthyPercent: health.healthyPercent, atRiskPercent: health.atRiskPercent),
            runningLow: runningLow.map { .init(id: $0.id, name: $0.name, status: $0.status, quantityOnHand: $0.quantityOnHand, unit: $0.unit) },
            pending: 0,
            updatedAt: now)
    }
}
