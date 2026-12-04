import XCTest
@testable import Magpie

/// Service workers keep counts for offline use, and iOS allows them in the web view only on app-bound hosts.
final class AppBoundDomainsTests: XCTestCase {
    private let domains = ["magpieinventory.com", "www.magpieinventory.com", "localhost"]

    func testTheRealSiteAndTheSimulatorsServerAreAppBound() {
        XCTAssertTrue(AppConfig.isAppBound(URL(string: "https://magpieinventory.com")!, domains: domains))
        XCTAssertTrue(AppConfig.isAppBound(URL(string: "https://MagpieInventory.com/o/acme/")!, domains: domains))
        XCTAssertTrue(AppConfig.isAppBound(URL(string: "http://localhost:3000")!, domains: domains))
    }

    func testAnyOtherServerIsntSoTheAppStillLoadsIt() {
        XCTAssertFalse(AppConfig.isAppBound(URL(string: "http://10.0.0.122:3000")!, domains: domains), "a Mac on the local network")
        XCTAssertFalse(AppConfig.isAppBound(URL(string: "https://staging.magpieinventory.com")!, domains: domains))
        XCTAssertFalse(AppConfig.isAppBound(URL(string: "https://magpieinventory.com.example.org")!, domains: domains))
    }

    func testInfoPlistListsTheRealSite() {
        let listed = Bundle(for: AppDelegate.self).object(forInfoDictionaryKey: "WKAppBoundDomains") as? [String] ?? []
        XCTAssertTrue(listed.contains("magpieinventory.com"))
        XCTAssertLessThanOrEqual(listed.count, 10, "iOS reads at most ten")
    }
}
