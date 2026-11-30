import Foundation

/// Opaque JSON; the native queue never inspects payloads.
enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
}

struct QueuedOperation: Codable, Equatable, Sendable {
    let id: String
    let type: String
    let payload: JSONValue
    let recordedAt: String

    enum CodingKeys: String, CodingKey {
        case id, type, payload
        case recordedAt = "recorded_at"
    }
}

struct QueueConfiguration: Codable, Equatable, Sendable {
    let token: String
    let apiBase: String
    let organization: String
    let expiresAt: String?

    enum CodingKeys: String, CodingKey {
        case token, organization
        case apiBase = "api_base"
        case expiresAt = "expires_at"
    }
}

/// Conflict / rejection recorded from a server outcome ("needs attention" log).
struct AttentionEntry: Codable, Equatable, Sendable {
    let id: String
    let type: String
    let status: String
    let message: String
    let occurredAt: Date
}

struct QueueSnapshot: Codable, Equatable, Sendable {
    var operations: [QueuedOperation] = []
    var attention: [AttentionEntry] = []
    var signInRequired = false
}

struct QueueStatus: Equatable, Sendable {
    let configured: Bool
    let organization: String?
    let pending: Int
}

struct DeviceInfo: Equatable, Sendable {
    let deviceId: String
}

enum ReplayOutcome: Equatable, Sendable {
    case notConfigured
    case nothingToSend
    case alreadyRunning
    case completed(attention: [AttentionEntry])
    case signInRequired
    case failed(retryAfter: TimeInterval)
}
