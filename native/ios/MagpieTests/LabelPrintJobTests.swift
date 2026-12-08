import XCTest
@testable import Magpie

/// Printing labels on a Bluetooth label printer (ADR-063): the page's writes arrive in order, split to what the link
/// takes, with the pauses the M110 needs.
@MainActor
final class LabelPrintJobTests: XCTestCase {
    private final class FakeLink: PrinterLink {
        var maximumWriteLength = 128
        var written: [Data] = []
        func write(_ data: Data) async throws { written.append(data) }
    }

    private func request(_ writes: [(bytes: [UInt8], delay: Int)], model: String = "m110") throws -> LabelPrintRequest {
        let json: [String: Any] = [
            "model": model, "label": 1, "total": 1,
            "writes": writes.map { ["data": Data($0.bytes).base64EncodedString(), "delay": $0.delay] }
        ]
        return try JSONDecoder().decode(LabelPrintRequest.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testTheWritesArriveInOrderWithTheirPauses() async throws {
        let writes = try request([ ([0x1b, 0x4e, 0x0d, 0x05], 30), ([0x1f, 0x11, 0x0a], 30), ([0x1f, 0xf0, 0x05, 0x00], 500) ]).printerWrites()
        let link = FakeLink()
        var pauses: [Duration] = []
        try await LabelPrintJob.run(writes, on: link) { pauses.append($0) }
        XCTAssertEqual(link.written, [ Data([0x1b, 0x4e, 0x0d, 0x05]), Data([0x1f, 0x11, 0x0a]), Data([0x1f, 0xf0, 0x05, 0x00]) ])
        XCTAssertEqual(pauses, [ .milliseconds(30), .milliseconds(30), .milliseconds(500) ])
    }

    func testAWriteLongerThanTheLinkTakesIsSplitWithoutAPauseInBetween() async throws {
        let writes = try request([ (Array(repeating: 0xff, count: 300), 20) ]).printerWrites()
        let link = FakeLink()
        link.maximumWriteLength = 128
        var pauses: [Duration] = []
        try await LabelPrintJob.run(writes, on: link) { pauses.append($0) }
        XCTAssertEqual(link.written.map(\.count), [ 128, 128, 44 ])
        XCTAssertEqual(pauses, [ .milliseconds(20) ], "one pause, after the whole write")
    }

    func testOnlyKnownPrintersAndReadableBytes() throws {
        XCTAssertThrowsError(try request([ ([0x00], 0) ], model: "zebra").printerWrites()) { XCTAssertEqual($0 as? LabelPrinterError, .unsupportedModel) }
        let bad = try JSONDecoder().decode(LabelPrintRequest.self, from: Data(#"{"model":"m110","writes":[{"data":"%%%","delay":0}]}"#.utf8))
        XCTAssertThrowsError(try bad.printerWrites()) { XCTAssertEqual($0 as? LabelPrinterError, .badData) }
        let slow = try request([ ([0x00], 60_000) ]).printerWrites()
        XCTAssertEqual(slow.first?.delay, .milliseconds(5_000), "a pause is capped")
    }

    func testPhomemoPrintersAreListedFirst() {
        XCTAssertTrue(BluetoothLabelPrinter.looksLikePrinter("M110"))
        XCTAssertTrue(BluetoothLabelPrinter.looksLikePrinter("Phomemo M220"))
        XCTAssertFalse(BluetoothLabelPrinter.looksLikePrinter("Jay's AirPods"))
    }

    func testEveryProblemHasWordsForThePage() {
        let all: [LabelPrinterError] = [ .badData, .unsupportedModel, .bluetoothOff, .bluetoothDenied, .bluetoothUnsupported,
                                         .noPrinterFound, .couldNotConnect, .notALabelPrinter, .lostConnection ]
        XCTAssertTrue(all.allSatisfy { !$0.message.isEmpty })
        XCTAssertEqual(LabelPrinterError.cancelled.message, "", "cancelling says nothing")
    }
}
