import UIKit
import XCTest
@testable import Magpie

/// iPad: the tabs as a sidebar when there's room, the tab bar when there isn't (ADR-061).
@MainActor
final class IPadSidebarTests: XCTestCase {
    func testAnIPadGetsTheSidebarStyleAndAPhoneDoesNot() throws {
        guard #available(iOS 18.0, *) else { throw XCTSkip("the sidebar style needs iOS 18") }
        let pad = UITabBarController()
        IPadSidebar.configure(pad, idiom: .pad)
        XCTAssertEqual(pad.mode, .tabSidebar)

        let phone = UITabBarController()
        IPadSidebar.configure(phone, idiom: .phone)
        XCTAssertEqual(phone.mode, .automatic)
    }

    func testTheSidebarShowsInLandscapeAndHidesWhenNarrow() throws {
        guard #available(iOS 18.0, *) else { throw XCTSkip("the sidebar style needs iOS 18") }
        XCTAssertTrue(IPadSidebar.showsSidebar(atWidth: 1194), "an 11-inch iPad in landscape")
        XCTAssertFalse(IPadSidebar.showsSidebar(atWidth: 834), "the same iPad in portrait")
        XCTAssertFalse(IPadSidebar.showsSidebar(atWidth: 694), "half of a 13-inch iPad in Split View")

        let controller = UITabBarController()
        IPadSidebar.configure(controller, idiom: .pad)
        IPadSidebar.update(controller, width: 834)
        XCTAssertTrue(controller.sidebar.isHidden)
        IPadSidebar.update(controller, width: 1194)
        XCTAssertFalse(controller.sidebar.isHidden)
    }

    func testTheSidebarHidesWithTheTabsWhileSignedOut() throws {
        guard #available(iOS 18.0, *) else { throw XCTSkip("the sidebar style needs iOS 18") }
        let controller = UITabBarController()
        IPadSidebar.configure(controller, idiom: .pad)
        IPadSidebar.update(controller, width: 1194, tabsShown: false)
        XCTAssertTrue(controller.sidebar.isHidden, "every tab would open the sign-in page")
        IPadSidebar.update(controller, width: 1194, tabsShown: true)
        XCTAssertFalse(controller.sidebar.isHidden)
    }

    func testTheTabsCantBeHiddenOrMoved() throws {
        guard #available(iOS 18.0, *) else { throw XCTSkip("the sidebar style needs iOS 18") }
        let controller = UITabBarController()
        IPadSidebar.configure(controller, idiom: .pad)
        controller.tabs = [ UITab(title: "Home", image: nil, identifier: "home") { _ in UIViewController() } ]
        IPadSidebar.fixTabs(controller)
        XCTAssertEqual(controller.tabs.first?.preferredPlacement, .fixed)
        XCTAssertEqual(controller.tabs.first?.allowsHiding, false)
    }

    func testAPhoneIsLeftAlone() {
        let phone = UITabBarController()
        IPadSidebar.configure(phone, idiom: .phone)
        IPadSidebar.update(phone, width: 1194) // a phone is never that wide, but nothing changes if it were
        if #available(iOS 18.0, *) { XCTAssertEqual(phone.mode, .automatic) }
    }
}
