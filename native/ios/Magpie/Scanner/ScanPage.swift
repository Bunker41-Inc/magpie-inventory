import Foundation

/// Where the Scan tab goes when there's no scanner head on screen to pull (ADR-081): the web Scan page, its camera
/// opening (`?open=1`). In the organization of the page on screen, so the device's copy of the Scan page opens with
/// no connection too (the service worker can't follow `/go/scan`'s redirect offline); anywhere else `/go/scan`, which
/// opens it in the organization last used.
enum ScanPage {
    static func url(from current: URL?, baseURL: URL) -> URL {
        var page = baseURL.appendingPathComponent("go").appendingPathComponent("scan")
        if let current, current.host == baseURL.host, current.port == baseURL.port {
            let parts = current.pathComponents.filter { $0 != "/" }
            if parts.count >= 2, parts[0] == "o", !parts[1].isEmpty {
                page = baseURL.appendingPathComponent("o").appendingPathComponent(parts[1]).appendingPathComponent("scan")
            }
        }
        var components = URLComponents(url: page, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "open", value: "1")]
        return components?.url ?? page
    }
}
