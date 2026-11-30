import Foundation

/// Maps incoming URLs (Universal Links and the `magpie://` dev scheme) to a URL on the configured base.
enum DeepLinkRouter {
    static let customScheme = "magpie"
    private static let allowedFirstSegments: Set<String> = ["s", "o"]

    static func destination(for url: URL, baseURL: URL) -> URL? {
        var path: String
        switch url.scheme?.lowercased() {
        case customScheme:
            // magpie://s/<code>  ->  /s/<code>;  magpie://o/<org>/...  ->  /o/<org>/...
            guard let host = url.host, !host.isEmpty else { return nil }
            path = "/" + host + url.path(percentEncoded: true)
        case "https", "http":
            guard let host = url.host?.lowercased(), host == baseURL.host?.lowercased() else { return nil }
            path = url.path(percentEncoded: true)
        default:
            return nil
        }
        let first = path.split(separator: "/", omittingEmptySubsequences: true).first.map(String.init)
        guard let first, allowedFirstSegments.contains(first) else { return nil }
        if first == "s", path.split(separator: "/").count < 2 { return nil }

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.percentEncodedPath = path
        components?.percentEncodedQuery = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery
        return components?.url
    }
}
