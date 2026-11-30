import Foundation
import OSLog

/// JSON persistence of the queue in Application Support with file protection
/// `completeUntilFirstUserAuthentication` (readable by background replay after first unlock).
struct QueueFileStore: Sendable {
    let fileURL: URL
    private static let log = Logger(subsystem: "ca.bunker41.magpieinventory", category: "offline-queue")

    static func defaultURL() throws -> URL {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: true)
        return dir.appendingPathComponent("offline-queue.json")
    }

    func load() -> QueueSnapshot {
        guard let data = try? Data(contentsOf: fileURL) else { return QueueSnapshot() }
        do {
            return try JSONDecoder.queue.decode(QueueSnapshot.self, from: data)
        } catch {
            // Never overwrite something we could not read: move it aside for recovery.
            Self.log.error("Queue file unreadable, preserving as .corrupt: \(error.localizedDescription)")
            let aside = fileURL.appendingPathExtension("corrupt")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: fileURL, to: aside)
            return QueueSnapshot()
        }
    }

    func save(_ snapshot: QueueSnapshot) throws {
        let data = try JSONEncoder.queue.encode(snapshot)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                               ofItemAtPath: fileURL.path)
    }

    func wipe() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

extension JSONEncoder {
    static var queue: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }
}

extension JSONDecoder {
    static var queue: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
