import Foundation

/// Ignores the same code repeated within `window` seconds (continuous scanning).
/// Time is injected so the logic is deterministic under test.
struct ScanDebouncer: Sendable {
    static let defaultWindow: TimeInterval = 1.5

    let window: TimeInterval
    private var lastAccepted: [String: TimeInterval] = [:]

    init(window: TimeInterval = ScanDebouncer.defaultWindow) {
        self.window = window
    }

    /// Returns true (and records the time) when the code should be reported.
    mutating func shouldAccept(_ code: String, at time: TimeInterval) -> Bool {
        if let last = lastAccepted[code], time - last < window { return false }
        lastAccepted[code] = time
        lastAccepted = lastAccepted.filter { time - $0.value < window }
        return true
    }

    mutating func reset() { lastAccepted.removeAll() }
}
