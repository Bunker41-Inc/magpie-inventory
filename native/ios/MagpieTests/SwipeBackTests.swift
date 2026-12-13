import UIKit
import XCTest
@testable import Magpie

/// The counter's thumbwheel and iOS 26's swipe back from anywhere ("swipe-back" component, ADR-094).
@MainActor
final class SwipeBackTests: XCTestCase {
    func testTheComponentIsCalledSwipeBack() {
        XCTAssertEqual(SwipeBackComponent.name, "swipe-back", "the web's bridge--swipe-back controller asks for this name")
    }

    func testOnlyTheSwipeFromAnywhereIsTurnedOff() throws {
        guard #available(iOS 26, *) else { throw XCTSkip("iOS 26 added the swipe from anywhere") }
        let navigation = UINavigationController(rootViewController: UIViewController())
        navigation.pushViewController(UIViewController(), animated: false)
        let fromAnywhere = try XCTUnwrap(navigation.interactiveContentPopGestureRecognizer)
        let fromTheEdge = try XCTUnwrap(navigation.interactivePopGestureRecognizer)
        let edgeWas = fromTheEdge.isEnabled

        MagpieWebViewController.setSwipeBackFromContent(false, in: navigation)
        XCTAssertFalse(fromAnywhere.isEnabled)
        XCTAssertEqual(fromTheEdge.isEnabled, edgeWas, "the edge swipe still goes back")

        MagpieWebViewController.setSwipeBackFromContent(true, in: navigation)
        XCTAssertTrue(fromAnywhere.isEnabled)
    }
}
