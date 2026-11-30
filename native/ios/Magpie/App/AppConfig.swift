import UIKit

enum AppConfig {
    /// From the `MagpieBaseURL` Info.plist key (build setting `MAGPIE_BASE_URL`).
    static let baseURL: URL = {
        let raw = Bundle.main.object(forInfoDictionaryKey: "MagpieBaseURL") as? String ?? ""
        return URL(string: raw) ?? URL(string: "https://magpieinventory.com")!
    }()

    static let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    static let userAgentPrefix = "Magpie iOS/\(appVersion);"
    /// AccentColor in the asset catalog: box teal #055c54, lighter #72cfc2 in dark mode.
    static let themeColor = UIColor(named: "AccentColor") ?? UIColor(red: 5 / 255, green: 92 / 255, blue: 84 / 255, alpha: 1)

    /// The pages' background (`--canvas` in application.css), behind every web view and screen,
    /// so moving between pages never flashes white.
    static let canvasColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x11 / 255, green: 0x0F / 255, blue: 0x0D / 255, alpha: 1)
            : UIColor(red: 0xFA / 255, green: 0xF6 / 255, blue: 0xEF / 255, alpha: 1)
    }

    static var pathConfigurationURL: URL { baseURL.appendingPathComponent("configurations/ios_v1.json") }
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }
}
