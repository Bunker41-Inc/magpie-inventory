import XCTest
@testable import Magpie

/// Print from the app ("print" component, docs/NATIVE.md): the system print sheet for the page on screen.
final class PrintComponentTests: XCTestCase {
    func testTheComponentIsCalledPrint() {
        XCTAssertEqual(PrintComponent.name, "print", "the web's bridge--print controller asks for this name")
    }

    func testThePrintJobIsNamedAfterThePage() {
        XCTAssertEqual(PrintComponent.jobName("Shopping list · Corner Café"), "Shopping list · Corner Café")
        XCTAssertEqual(PrintComponent.jobName("  Shopping list \n"), "Shopping list")
    }

    func testAPageWithoutATitleIsMagpie() {
        XCTAssertEqual(PrintComponent.jobName(nil), "Magpie")
        XCTAssertEqual(PrintComponent.jobName("   "), "Magpie")
    }
}
