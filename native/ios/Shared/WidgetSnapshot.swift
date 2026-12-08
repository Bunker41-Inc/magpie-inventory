import Foundation

/// What the widgets show (ADR-059), kept by the app in the App Group's container and only read by the widget
/// extension, which never goes online or into the Keychain. The app writes it from `GET /api/v1/summary` and its
/// offline queue, and wipes it on sign-out so the next person on the phone doesn't see the last one's stock.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    struct Health: Codable, Equatable, Sendable {
        var healthy: Int
        var low: Int
        var out: Int
        var noMinimum: Int
        var total: Int
        var healthyPercent: Int
        var atRiskPercent: Int
    }

    struct Item: Codable, Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        /// "out" or "low".
        var status: String
        var quantityOnHand: String
        var unit: String?
    }

    var signedIn: Bool
    var organizationName: String?
    /// The organization's address on the server, for links into the app: <base>/o/<slug>/…
    var organizationURL: String?
    var health: Health?
    var runningLow: [Item]
    /// Changes kept on the phone that haven't been sent yet (the offline queue).
    var pending: Int
    /// When the server's numbers were fetched.
    var updatedAt: Date?

    static let signedOut = WidgetSnapshot(signedIn: false, organizationName: nil, organizationURL: nil, health: nil,
                                          runningLow: [], pending: 0, updatedAt: nil)

    /// The widget gallery's preview: made-up numbers, never anyone's stock.
    static let preview = WidgetSnapshot(
        signedIn: true, organizationName: "Demo Hardware Co", organizationURL: nil,
        health: Health(healthy: 64, low: 18, out: 6, noMinimum: 12, total: 100, healthyPercent: 64, atRiskPercent: 24),
        runningLow: [
            Item(id: 1, name: "Nitrile gloves (M)", status: "out", quantityOnHand: "0", unit: "box"),
            Item(id: 2, name: "Cable ties 200 mm", status: "low", quantityOnHand: "40", unit: "ea"),
            Item(id: 3, name: "Drill bits 6 mm", status: "low", quantityOnHand: "3", unit: "ea"),
            Item(id: 4, name: "Duct tape", status: "low", quantityOnHand: "2", unit: "roll")
        ],
        pending: 3, updatedAt: Date())

    /// A link into the app for a widget (`path` after /o/<slug>), or nil when signed out.
    func link(_ path: String = "") -> URL? {
        guard signedIn, let organizationURL else { return nil }
        return URL(string: organizationURL + path)
    }
}

/// The snapshot's file in the App Group's container. `MagpieAppGroup` in each target's Info.plist names the group
/// (`APP_GROUP_IDENTIFIER` in project.yml), so a copy signed for another team only changes the build setting.
enum WidgetStore {
    static let fileName = "widget-snapshot.json"

    static var defaultURL: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "MagpieAppGroup") as? String, !group.isEmpty,
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        return container.appendingPathComponent(fileName)
    }

    static func read(from url: URL? = defaultURL) -> WidgetSnapshot {
        guard let url, let data = try? Data(contentsOf: url),
              let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data) else { return .signedOut }
        return snapshot
    }

    static func write(_ snapshot: WidgetSnapshot, to url: URL? = defaultURL) throws {
        guard let url else { return }
        try encoder.encode(snapshot).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
