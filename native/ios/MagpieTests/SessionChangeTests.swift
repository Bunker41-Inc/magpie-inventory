import XCTest
@testable import Magpie

final class SessionChangeTests: XCTestCase {
    private let base = URL(string: "http://10.0.0.122:3000")!

    private func restarts(_ from: String?, _ to: String) -> Bool {
        SessionChange.restartsTabs(from: from.map { URL(string: "http://10.0.0.122:3000\($0)")! },
                                   to: URL(string: "http://10.0.0.122:3000\(to)")!, baseURL: base)
    }

    func testSigningInRestartsTheTabs() {
        XCTAssertTrue(restarts("/users/sign_in", "/o/demo-hardware-co/"))
        XCTAssertTrue(restarts("/users/two_factor", "/o/demo-hardware-co/items"))
        XCTAssertTrue(restarts("/organizations/new", "/o/new-co/"), "the first organization, after signing up")
    }

    func testSigningOutRestartsTheTabs() {
        XCTAssertTrue(restarts("/o/demo-hardware-co/settings", "/users/sign_in"))
        XCTAssertTrue(restarts("/account/security", "/users/sign_in"))
    }

    func testOrdinaryVisitsDoNot() {
        XCTAssertFalse(restarts("/o/demo-hardware-co/", "/o/demo-hardware-co/items"))
        XCTAssertFalse(restarts("/users/sign_in", "/users/two_factor"), "still signing in")
        XCTAssertFalse(restarts("/users/sign_in", "/help/privacy"), "reading a page while signed out")
        XCTAssertFalse(restarts("/users/sign_in", "/users/password/new"))
    }

    func testFreshTabsCantRestartAgain() {
        // A restarted tab opens at /go/... and, signed out, is redirected to sign in.
        XCTAssertFalse(restarts(nil, "/go/home"))
        XCTAssertFalse(restarts("/go/home", "/users/sign_in"))
        XCTAssertFalse(restarts("/users/sign_in", "/users/sign_in"))
    }

    func testOtherHostsAreIgnored() {
        XCTAssertFalse(SessionChange.restartsTabs(from: URL(string: "http://10.0.0.122:3000/users/sign_in"),
                                                  to: URL(string: "https://example.com/o/x")!, baseURL: base))
    }
}
