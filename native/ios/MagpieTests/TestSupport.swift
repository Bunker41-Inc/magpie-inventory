import Foundation
@testable import Magpie

final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data] = [:]
    func read(_ key: String) -> Data? { lock.withLock { items[key] } }
    func write(_ data: Data, for key: String) throws { lock.withLock { items[key] = data } }
    func delete(_ key: String) { lock.withLock { _ = items.removeValue(forKey: key) } }
    var isEmpty: Bool { lock.withLock { items.isEmpty } }
}

/// Mock server. Handler returns (status, body) or throws to simulate a network error.
final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest, Data) throws -> (Int, Data)
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _handler: Handler?
    nonisolated(unsafe) private static var _requests: [(URLRequest, Data)] = []

    static var handler: Handler? {
        get { lock.withLock { _handler } }
        set { lock.withLock { _handler = newValue; _requests = [] } }
    }
    static var requests: [(URLRequest, Data)] { lock.withLock { _requests } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                body.append(buffer, count: n)
            }
            stream.close()
        } else if let data = request.httpBody {
            body = data
        }
        Self.lock.withLock { Self._requests.append((request, body)) }
        guard let handler = Self.handler else { client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return }
        do {
            let (status, data) = try handler(request, body)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

func makeOp(_ id: String, at recordedAt: String = "2026-01-01T10:00:00.000Z", type: String = "adjust") -> QueuedOperation {
    QueuedOperation(id: id, type: type, payload: .object(["qty": .number(2), "note": .string(id)]), recordedAt: recordedAt)
}

func makeTempFileURL() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("magpie-tests-\(UUID().uuidString)").appendingPathComponent("queue.json")
}

func results(_ pairs: [(String, String)], message: String? = nil) -> Data {
    let items = pairs.map { id, status -> [String: Any] in
        var d: [String: Any] = ["id": id, "status": status]
        if status != "applied", let message { d["message"] = message }
        return d
    }
    return try! JSONSerialization.data(withJSONObject: ["results": items])
}
