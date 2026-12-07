import XCTest
@testable import Magpie

/// `GET /api/v1/summary` as the server sends it.
private let summary = Data("""
{"organization":{"slug":"acme","name":"Acme Supply"},
 "health":{"healthy":64,"low":18,"out":6,"no_minimum":12,"total":100,"healthy_percent":64,"at_risk_percent":24},
 "running_low":[{"id":7,"name":"Gloves","status":"out","quantity_on_hand":"0","unit":"box"},
                {"id":9,"name":"Tape","status":"low","quantity_on_hand":"2.5","unit":null}],
 "generated_at":"2026-12-07T15:00:00Z"}
""".utf8)

/// How many times the writer asked WidgetKit to draw the widgets again.
private final class Reloads: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    var count: Int { lock.withLock { value } }
    func add() { lock.withLock { value += 1 } }
}

/// The widgets' snapshot (ADR-059): from `GET /api/v1/summary` and the offline queue, kept in the App Group.
final class WidgetSnapshotTests: XCTestCase {
    private let base = URL(string: "https://app.test/")!
    private let config = QueueConfiguration(token: "tok123", apiBase: "/api/v1", organization: "acme", expiresAt: nil)
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("magpie-widgets-\(UUID().uuidString)")
    private let reloads = Reloads()

    override func setUp() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        MockURLProtocol.handler = nil
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private var snapshotURL: URL { directory.appendingPathComponent(WidgetStore.fileName) }

    private func makeQueue() -> OfflineQueueService {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [MockURLProtocol.self]
        return OfflineQueueService(store: QueueFileStore(fileURL: directory.appendingPathComponent("queue.json")),
                                   secrets: InMemorySecretStore(), session: URLSession(configuration: session), baseURL: base)
    }

    @MainActor
    private func makeWriter(_ queue: OfflineQueueService) -> WidgetSnapshotWriter {
        let reloads = reloads
        return WidgetSnapshotWriter(queue: queue, url: snapshotURL, baseURL: base, reload: { reloads.add() })
    }

    func testTheServersSummaryBecomesTheWidgetsSnapshot() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = try SummaryResponse.decode(summary).snapshot(baseURL: base, now: now)
        XCTAssertTrue(snapshot.signedIn)
        XCTAssertEqual(snapshot.organizationName, "Acme Supply")
        XCTAssertEqual(snapshot.health, .init(healthy: 64, low: 18, out: 6, noMinimum: 12, total: 100, healthyPercent: 64, atRiskPercent: 24))
        XCTAssertEqual(snapshot.runningLow.map(\.name), ["Gloves", "Tape"])
        XCTAssertNil(snapshot.runningLow[1].unit)
        XCTAssertEqual(snapshot.updatedAt, now)
        XCTAssertEqual(snapshot.link("/items?stock=low")?.absoluteString, "https://app.test/o/acme/items?stock=low")
        XCTAssertNil(WidgetSnapshot.signedOut.link("/"), "signed out, a widget opens the app without a page")
    }

    func testTheStoreKeepsTheSnapshotAndReadsSignedOutWithoutOne() throws {
        XCTAssertEqual(WidgetStore.read(from: snapshotURL), .signedOut)
        XCTAssertEqual(WidgetStore.read(from: nil), .signedOut, "no App Group: the signed-out widgets")
        var preview = WidgetSnapshot.preview
        preview.updatedAt = Date(timeIntervalSince1970: 1_800_000_000)
        try WidgetStore.write(preview, to: snapshotURL)
        XCTAssertEqual(WidgetStore.read(from: snapshotURL), preview)
    }

    @MainActor
    func testRefreshFetchesTheSummaryWithTheDeviceTokenAndCountsWhatsWaiting() async throws {
        let queue = makeQueue()
        try await queue.configure(config)
        try await queue.enqueue(makeOp("a"))
        try await queue.enqueue(makeOp("b"))
        MockURLProtocol.handler = { request, _ in
            XCTAssertEqual(request.url?.absoluteString, "https://app.test/api/v1/summary")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok123")
            return (200, summary)
        }
        let writer = makeWriter(queue)
        await writer.refresh(force: true)

        let snapshot = WidgetStore.read(from: snapshotURL)
        XCTAssertTrue(snapshot.signedIn)
        XCTAssertEqual(snapshot.health?.healthyPercent, 64)
        XCTAssertEqual(snapshot.pending, 2)
        XCTAssertEqual(reloads.count, 1)

        // A third change: only the count changes, with no request.
        try await queue.enqueue(makeOp("c"))
        MockURLProtocol.handler = { _, _ in XCTFail("no request for the count"); return (500, Data()) }
        await writer.updatePending()
        XCTAssertEqual(WidgetStore.read(from: snapshotURL).pending, 3)
        XCTAssertEqual(WidgetStore.read(from: snapshotURL).health?.healthyPercent, 64)
        XCTAssertEqual(reloads.count, 2)

        // Opening the app again straight away doesn't fetch again.
        await writer.refresh()
        XCTAssertEqual(reloads.count, 2)
    }

    @MainActor
    func testAFailedFetchKeepsTheLastNumbers() async throws {
        let queue = makeQueue()
        try await queue.configure(config)
        MockURLProtocol.handler = { _, _ in (200, summary) }
        let writer = makeWriter(queue)
        await writer.refresh(force: true)
        MockURLProtocol.handler = { _, _ in (503, Data()) }
        await writer.refresh(force: true)
        XCTAssertEqual(WidgetStore.read(from: snapshotURL).organizationName, "Acme Supply")
    }

    @MainActor
    func testNotSetUpOrSignedOutShowsNobodysStock() async throws {
        let queue = makeQueue()
        let writer = makeWriter(queue)
        await writer.refresh(force: true) // no device token yet
        XCTAssertEqual(WidgetStore.read(from: snapshotURL), .signedOut)

        try await queue.configure(config)
        MockURLProtocol.handler = { _, _ in (200, summary) }
        await writer.refresh(force: true)
        XCTAssertTrue(WidgetStore.read(from: snapshotURL).signedIn)

        writer.signedOut()
        XCTAssertEqual(WidgetStore.read(from: snapshotURL), .signedOut)
    }
}
