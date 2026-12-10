import Foundation

/// Signing in or out changes what every tab should show. Each tab loads its page the first
/// time it's selected, so a tab opened while signed out sits on the sign-in page, and after
/// signing in from another tab it would only bounce to the dashboard. When a visit crosses
/// the sign-in boundary, the app starts every tab again instead.
///
/// Both directions start from pages that only exist on one side of it, so the fresh tabs
/// (which open at `/go/...`) can't trigger another restart.
enum SessionChange {
    /// Signing in, and choosing an organization to work in before there is one.
    private static let signInPaths = [
        "/users/sign_in", "/users/two_factor", "/users/sign_up", "/users/password",
        "/users/confirmation", "/users/unlock", "/organizations/new",
    ]
    /// Pages only someone signed in can see.
    private static let signedInPaths = ["/o/", "/account"]

    static func restartsTabs(from: URL?, to: URL, baseURL: URL) -> Bool {
        guard let from, from.host == baseURL.host, to.host == baseURL.host else { return false }
        let signedIn = matches(from, signInPaths) && to.path.hasPrefix("/o/")
        let signedOut = matches(from, signedInPaths) && to.path == "/users/sign_in"
        return signedIn || signedOut
    }

    /// Whether the tab bar belongs on screen, from where a tab's first page landed after its `/go/...` address
    /// redirected. In an organization it does. Signing in, or making a first organization, it doesn't: every tab
    /// would land on that same page. `nil` for anything else (the offline page, another site) leaves the bar as it is.
    static func showsTabs(firstPage url: URL, baseURL: URL) -> Bool? {
        guard url.host == baseURL.host else { return nil }
        if url.path.hasPrefix("/o/") { return true }
        if matches(url, signInPaths) { return false }
        return nil
    }

    private static func matches(_ url: URL, _ prefixes: [String]) -> Bool {
        prefixes.contains { url.path.hasPrefix($0) }
    }
}
