import XCTest
@testable import Magpie

final class OfflineQueueServiceTests: XCTestCase {
    private let base = URL(string: "https://app.test")!
    private var fileURL: URL!
    private var secrets: InMemorySecretStore!

    private let config = QueueConfiguration(token: "tok123", apiBase: "/api/v1", organization: "acme", expiresAt: nil)

    override func setUp() {
        fileURL = makeTempFileURL()
        secrets = InMemorySecretStore()
        MockURLProtocol.handler = nil
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
    }

    private func makeService() -> OfflineQueueService {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MockURLProtocol.self]
        return OfflineQueueService(store: QueueFileStore(fileURL: fileURL), secrets: secrets,
                                   session: URLSession(configuration: cfg), baseURL: base,
                                   now: { Date(timeIntervalSince1970: 1_800_000_000) })
    }

    func testPersistsAndReloadsInRecordedAtOrder() async throws {
        let service = makeService()
        try await service.enqueue(makeOp("b", at: "2026-01-01T10:00:02.000Z"))
        try await service.enqueue(makeOp("a", at: "2026-01-01T10:00:01.000Z"))
        try await service.enqueue(makeOp("c", at: "2026-01-01T10:00:03Z"))

        let reloaded = makeService()
        let ids = await reloaded.pendingOperations().map(\.id)
        XCTAssertEqual(ids, ["a", "b", "c"])
        let payload = await reloaded.pendingOperations().first?.payload
        XCTAssertEqual(payload, .object(["qty": .number(2), "note": .string("a")]))
    }

    func testDuplicateIdIsIgnored() async throws {
        let service = makeService()
        try await service.enqueue(makeOp("a"))
        try await service.enqueue(makeOp("a"))
        let count = await service.status().pending
        XCTAssertEqual(count, 1)
    }

    func testFileIsWrittenAndSurvivesCorruptionWithoutDeletion() async throws {
        let service = makeService()
        try await service.enqueue(makeOp("a"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        try Data("not json".utf8).write(to: fileURL)
        let reloaded = makeService()
        let pending = await reloaded.status().pending
        XCTAssertEqual(pending, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.appendingPathExtension("corrupt").path))
    }

    func testAppliedConflictRejectedAreRemovedAndAttentionLogged() async throws {
        let service = makeService()
        try await service.configure(config)
        for id in ["a", "b", "c"] { try await service.enqueue(makeOp(id, at: "2026-01-01T10:00:0\(id == "a" ? 1 : id == "b" ? 2 : 3)Z")) }
        MockURLProtocol.handler = { _, _ in (200, results([("a", "applied"), ("b", "conflict"), ("c", "rejected")], message: "Stock changed")) }

        let outcome = await service.replay()
        guard case .completed(let attention) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(attention.map(\.id), ["b", "c"])
        XCTAssertEqual(attention.map(\.message), ["Stock changed", "Stock changed"])
        let status = await service.status()
        XCTAssertEqual(status.pending, 0)
        let log = await service.attentionLog().count
        XCTAssertEqual(log, 2)
    }

    func testRequestShapeAndAuthorization() async throws {
        let service = makeService()
        try await service.configure(config)
        try await service.enqueue(makeOp("b", at: "2026-01-01T10:00:02Z"))
        try await service.enqueue(makeOp("a", at: "2026-01-01T10:00:01Z"))
        MockURLProtocol.handler = { _, _ in (200, results([("a", "applied"), ("b", "applied")])) }
        _ = await service.replay()

        let (request, body) = try XCTUnwrap(MockURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "https://app.test/api/v1/sync/mutations")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok123")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertNotNil(json["sent_at"] as? String)
        let ids = (json["mutations"] as? [[String: Any]])?.compactMap { $0["id"] as? String }
        XCTAssertEqual(ids, ["a", "b"])
        XCTAssertNotNil((json["mutations"] as? [[String: Any]])?.first?["recorded_at"])
    }

    func testBatchesOfAtMost100() async throws {
        let service = makeService()
        try await service.configure(config)
        for i in 0..<150 { try await service.enqueue(makeOp("op\(i)", at: "2026-01-01T10:00:00.\(String(format: "%03d", i))Z")) }
        MockURLProtocol.handler = { _, body in
            let json = try JSONSerialization.jsonObject(with: body) as! [String: Any]
            let ids = (json["mutations"] as! [[String: Any]]).map { $0["id"] as! String }
            return (200, results(ids.map { ($0, "applied") }))
        }
        _ = await service.replay()
        XCTAssertEqual(MockURLProtocol.requests.count, 2)
        let pending = await service.status().pending
        XCTAssertEqual(pending, 0)
    }

    func testNetworkErrorKeepsOperationsAndBacksOff() async throws {
        let service = makeService()
        try await service.configure(config)
        try await service.enqueue(makeOp("a"))
        MockURLProtocol.handler = { _, _ in throw URLError(.notConnectedToInternet) }
        let first = await service.replay()
        XCTAssertEqual(first, .failed(retryAfter: 5))
        let second = await service.replay()
        XCTAssertEqual(second, .failed(retryAfter: 10))
        let pending = await service.status().pending
        XCTAssertEqual(pending, 1)
    }

    func testServerErrorKeepsOperations() async throws {
        let service = makeService()
        try await service.configure(config)
        try await service.enqueue(makeOp("a"))
        MockURLProtocol.handler = { _, _ in (503, Data()) }
        let outcome = await service.replay()
        guard case .failed = outcome else { return XCTFail("\(outcome)") }
        let pending = await service.status().pending
        XCTAssertEqual(pending, 1)
    }

    func testMissingOrUnknownResultKeepsOperation() async throws {
        let service = makeService()
        try await service.configure(config)
        try await service.enqueue(makeOp("a", at: "2026-01-01T10:00:01Z"))
        try await service.enqueue(makeOp("b", at: "2026-01-01T10:00:02Z"))
        MockURLProtocol.handler = { _, _ in (200, results([("a", "applied"), ("b", "mystery")])) }
        _ = await service.replay()
        let ids = await service.pendingOperations().map(\.id)
        XCTAssertEqual(ids, ["b"])
    }

    func testUnauthorizedMarksSignInRequiredKeepsQueueAndStopsRetrying() async throws {
        let service = makeService()
        try await service.configure(config)
        try await service.enqueue(makeOp("a"))
        MockURLProtocol.handler = { _, _ in (401, Data()) }

        let outcome = await service.replay()
        XCTAssertEqual(outcome, .signInRequired)
        let signIn = await service.signInRequired
        XCTAssertTrue(signIn)
        let status = await service.status()
        XCTAssertEqual(status.pending, 1)
        XCTAssertFalse(status.configured, "reports unconfigured so the web view fetches a new token")

        let before = MockURLProtocol.requests.count
        let again = await service.replay()
        XCTAssertEqual(again, .signInRequired)
        XCTAssertEqual(MockURLProtocol.requests.count, before, "no further requests until reconfigured")

        // Persisted across relaunch.
        let reloaded = makeService()
        let persisted = await reloaded.signInRequired
        XCTAssertTrue(persisted)

        // Reconfiguring with a new token resumes replay.
        try await service.configure(QueueConfiguration(token: "fresh", apiBase: "/api/v1", organization: "acme", expiresAt: nil))
        MockURLProtocol.handler = { _, _ in (200, results([("a", "applied")])) }
        _ = await service.replay()
        let pending = await service.status().pending
        XCTAssertEqual(pending, 0)
        XCTAssertEqual(MockURLProtocol.requests.last?.0.value(forHTTPHeaderField: "Authorization"), "Bearer fresh")
    }

    func testNotConfiguredDoesNotSend() async throws {
        let service = makeService()
        try await service.enqueue(makeOp("a"))
        MockURLProtocol.handler = { _, _ in (200, Data()) }
        let outcome = await service.replay()
        XCTAssertEqual(outcome, .notConfigured)
        XCTAssertTrue(MockURLProtocol.requests.isEmpty)
    }

    func testClearWipesEverything() async throws {
        let service = makeService()
        try await service.configure(config)
        try await service.enqueue(makeOp("a"))
        MockURLProtocol.handler = { _, _ in (200, results([("a", "conflict")], message: "x")) }
        try await service.enqueue(makeOp("b"))
        _ = await service.replay()
        let device = await service.deviceInfo()

        await service.clear()
        let status = await service.status()
        XCTAssertEqual(status, QueueStatus(configured: false, organization: nil, pending: 0))
        let log = await service.attentionLog()
        XCTAssertTrue(log.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertNil(secrets.read("queue-config"))
        let reloaded = await makeService().status()
        XCTAssertEqual(reloaded.pending, 0)
        let deviceAfter = await service.deviceInfo()
        XCTAssertEqual(device, deviceAfter, "device id is a stable identity, not account data")
    }

    func testDeviceIdIsStable() async {
        let a = await makeService().deviceInfo()
        let b = await makeService().deviceInfo()
        XCTAssertEqual(a, b)
        XCTAssertNotNil(UUID(uuidString: a.deviceId))
    }

    func testStatusReportsOrganization() async throws {
        let service = makeService()
        try await service.configure(config)
        try await service.enqueue(makeOp("a"))
        let status = await service.status()
        XCTAssertEqual(status, QueueStatus(configured: true, organization: "acme", pending: 1))
    }

    func testEndpointBuilding() throws {
        XCTAssertEqual(try OfflineQueueService.endpoint(baseURL: base, apiBase: "/api/v1/").absoluteString, "https://app.test/api/v1/sync/mutations")
        XCTAssertEqual(try OfflineQueueService.endpoint(baseURL: base, apiBase: "api/v1").absoluteString, "https://app.test/api/v1/sync/mutations")
        XCTAssertEqual(try OfflineQueueService.endpoint(baseURL: base, apiBase: "https://api.test/v1").absoluteString, "https://api.test/v1/sync/mutations")
    }

    func testBackoffCapsAtFiveMinutes() {
        XCTAssertEqual(OfflineQueueService.backoffDelay(failures: 0), 0)
        XCTAssertEqual(OfflineQueueService.backoffDelay(failures: 1), 5)
        XCTAssertEqual(OfflineQueueService.backoffDelay(failures: 3), 20)
        XCTAssertEqual(OfflineQueueService.backoffDelay(failures: 50), 300)
    }
}
