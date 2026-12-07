import UIKit

enum AppConfig {
    /// From the `MagpieBaseURL` Info.plist key (build setting `MAGPIE_BASE_URL`).
    static let baseURL: URL = {
        let raw = Bundle.main.object(forInfoDictionaryKey: "MagpieBaseURL") as? String ?? ""
        return URL(string: raw) ?? URL(string: "https://magpieinventory.com")!
    }()

    static let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    static let userAgentPrefix = "Magpie iOS/\(appVersion);"
    /// AccentColor in the asset catalog: teal #00675e, mint #3ddbc3 in dark mode (ADR-056).
    static let themeColor = UIColor(named: "AccentColor") ?? UIColor(red: 0 / 255, green: 103 / 255, blue: 94 / 255, alpha: 1)

    /// The pages' background (`--canvas` in application.css), behind every web view and screen,
    /// so moving between pages never flashes white.
    static let canvasColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x0A / 255, green: 0x0D / 255, blue: 0x12 / 255, alpha: 1)
            : UIColor(red: 0xF2 / 255, green: 0xF4 / 255, blue: 0xF7 / 255, alpha: 1)
    }

    static var pathConfigurationURL: URL { baseURL.appendingPathComponent("configurations/ios_v1.json") }

    /// `WKAppBoundDomains` in Info.plist: the hosts iOS lets run a service worker in the web view.
    static let appBoundDomains = Bundle.main.object(forInfoDictionaryKey: "WKAppBoundDomains") as? [String] ?? []

    /// Whether the web views keep to the app-bound hosts, which is what turns service workers on (they keep counts
    /// for offline use, pwa/service-worker.js). Only when the server is one of them: a build pointed anywhere else
    /// (a Mac's address on the local network) would load nothing at all.
    static var limitsToAppBoundDomains: Bool { isAppBound(baseURL, domains: appBoundDomains) }

    static func isAppBound(_ url: URL, domains: [String]) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return domains.contains { $0.lowercased() == host }
    }
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }
}
