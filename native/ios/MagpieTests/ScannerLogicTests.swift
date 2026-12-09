import AVFoundation
import Vision
import XCTest
@preconcurrency import HotwireNative
@testable import Magpie

final class ScanDebouncerTests: XCTestCase {
    func testSameCodeWithinWindowIsIgnored() {
        var d = ScanDebouncer()
        XCTAssertTrue(d.shouldAccept("A", at: 0))
        XCTAssertFalse(d.shouldAccept("A", at: 0.5))
        XCTAssertFalse(d.shouldAccept("A", at: 1.49))
    }

    func testSameCodeAfterWindowIsAccepted() {
        var d = ScanDebouncer()
        XCTAssertTrue(d.shouldAccept("A", at: 0))
        XCTAssertTrue(d.shouldAccept("A", at: 1.5))
        XCTAssertFalse(d.shouldAccept("A", at: 2.0))
    }

    func testDifferentCodesAreIndependent() {
        var d = ScanDebouncer()
        XCTAssertTrue(d.shouldAccept("A", at: 0))
        XCTAssertTrue(d.shouldAccept("B", at: 0.1))
        XCTAssertFalse(d.shouldAccept("A", at: 0.2))
        XCTAssertFalse(d.shouldAccept("B", at: 0.3))
    }

    func testIgnoredRepeatDoesNotExtendWindow() {
        var d = ScanDebouncer()
        XCTAssertTrue(d.shouldAccept("A", at: 0))
        XCTAssertFalse(d.shouldAccept("A", at: 1.0))
        XCTAssertTrue(d.shouldAccept("A", at: 1.6))
    }

    func testDefaultWindowIsOnePointFiveSeconds() {
        XCTAssertEqual(ScanDebouncer().window, 1.5)
    }
}

final class ScanSymbologyTests: XCTestCase {
    func testVisionMapping() {
        let cases: [(VNBarcodeSymbology, String)] = [
            (.qr, "qr_code"), (.code128, "code_128"), (.code39, "code_39"), (.code39FullASCII, "code_39"),
            (.code93, "code_93"), (.ean13, "ean_13"), (.ean8, "ean_8"), (.upce, "upc_e"),
            (.i2of5, "itf"), (.itf14, "itf"), (.dataMatrix, "data_matrix"), (.pdf417, "pdf_417"),
            (.microPDF417, "pdf_417"), (.aztec, "aztec"), (.codabar, "codabar"),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(ScanSymbology(vision: input)?.rawValue, expected, "\(input)")
        }
        XCTAssertNil(ScanSymbology(vision: .gs1DataBar))
    }

    func testAVFoundationMapping() {
        let cases: [(AVMetadataObject.ObjectType, String)] = [
            (.qr, "qr_code"), (.code128, "code_128"), (.code39, "code_39"), (.code39Mod43, "code_39"),
            (.code93, "code_93"), (.ean13, "ean_13"), (.ean8, "ean_8"), (.upce, "upc_e"),
            (.interleaved2of5, "itf"), (.itf14, "itf"), (.dataMatrix, "data_matrix"),
            (.pdf417, "pdf_417"), (.aztec, "aztec"),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(ScanSymbology(av: input)?.rawValue, expected, "\(input)")
        }
        XCTAssertNil(ScanSymbology(av: .face))
    }

    func testEveryRequestedSymbologyMapsIntoVocabulary() {
        let vocabulary = Set(ScanSymbology.allCases.map(\.rawValue))
        XCTAssertEqual(vocabulary, ["qr_code", "code_128", "code_39", "code_93", "ean_13", "ean_8", "upc_a", "upc_e",
                                    "itf", "data_matrix", "pdf_417", "aztec", "codabar"])
        for s in ScanSymbology.visionSymbologies { XCTAssertNotNil(ScanSymbology(vision: s)) }
        for t in ScanSymbology.avObjectTypes { XCTAssertNotNil(ScanSymbology(av: t)) }
    }

    func testUPCANormalization() {
        XCTAssertEqual(ScannedCode.normalized(code: "0036000291452", symbology: .ean13),
                       ScannedCode(code: "036000291452", symbology: .upcA))
        XCTAssertEqual(ScannedCode.normalized(code: "4006381333931", symbology: .ean13),
                       ScannedCode(code: "4006381333931", symbology: .ean13))
        XCTAssertEqual(ScannedCode.normalized(code: "0ABC", symbology: .code128),
                       ScannedCode(code: "0ABC", symbology: .code128))
    }
}

final class DeepLinkAndScanTabTests: XCTestCase {
    private let base = URL(string: "https://app.example.com")!

    func testUniversalLinks() {
        XCTAssertEqual(DeepLinkRouter.destination(for: URL(string: "https://app.example.com/s/AB12")!, baseURL: base)?.absoluteString,
                       "https://app.example.com/s/AB12")
        XCTAssertEqual(DeepLinkRouter.destination(for: URL(string: "https://app.example.com/o/acme/items?q=x")!, baseURL: base)?.absoluteString,
                       "https://app.example.com/o/acme/items?q=x")
        XCTAssertNil(DeepLinkRouter.destination(for: URL(string: "https://evil.test/s/AB12")!, baseURL: base))
        XCTAssertNil(DeepLinkRouter.destination(for: URL(string: "https://app.example.com/users/sign_out")!, baseURL: base))
    }

    func testCustomSchemeMapsOntoBase() {
        let local = URL(string: "http://localhost:3000")!
        XCTAssertEqual(DeepLinkRouter.destination(for: URL(string: "magpie://s/AB12")!, baseURL: local)?.absoluteString,
                       "http://localhost:3000/s/AB12")
        XCTAssertEqual(DeepLinkRouter.destination(for: URL(string: "magpie://o/acme/items/5")!, baseURL: local)?.absoluteString,
                       "http://localhost:3000/o/acme/items/5")
        XCTAssertNil(DeepLinkRouter.destination(for: URL(string: "magpie://s")!, baseURL: local))
        XCTAssertNil(DeepLinkRouter.destination(for: URL(string: "magpie://settings/x")!, baseURL: local))
        XCTAssertNil(DeepLinkRouter.destination(for: URL(string: "ftp://s/x")!, baseURL: local))
    }

    // The Scan tab with no scanner head on screen (ADR-081): the Scan page, its camera opening, in the organization on
    // screen so the device's copy opens offline.
    func testScanTabOpensTheScanPageInTheOrganizationOnScreen() {
        let base = URL(string: "https://magpieinventory.com")!
        XCTAssertEqual(ScanPage.url(from: URL(string: "https://magpieinventory.com/o/acme/items/5")!, baseURL: base).absoluteString,
                       "https://magpieinventory.com/o/acme/scan?open=1")
        XCTAssertEqual(ScanPage.url(from: URL(string: "https://magpieinventory.com/o/acme/")!, baseURL: base).absoluteString,
                       "https://magpieinventory.com/o/acme/scan?open=1")
        let local = URL(string: "http://localhost:3000")!
        XCTAssertEqual(ScanPage.url(from: URL(string: "http://localhost:3000/o/kestrel-steel/counts/3")!, baseURL: local).absoluteString,
                       "http://localhost:3000/o/kestrel-steel/scan?open=1")
    }

    func testScanTabOpensTheLastOrganizationsScanPageFromAnywhereElse() {
        let base = URL(string: "https://magpieinventory.com")!
        for current in [nil, URL(string: "https://magpieinventory.com/users/sign_in"), URL(string: "https://magpieinventory.com/account"),
                        URL(string: "https://magpieinventory.com/o/"), URL(string: "https://other.example.com/o/acme/items")] {
            XCTAssertEqual(ScanPage.url(from: current, baseURL: base).absoluteString, "https://magpieinventory.com/go/scan?open=1",
                           String(describing: current))
        }
    }
}

/// How the bundled path configuration presents the Scan page (the server's, NativeConfigurationsController, matches it).
final class ScanPagePresentationTests: XCTestCase {
    private func properties(_ path: String) throws -> PathProperties {
        let file = try XCTUnwrap(Bundle(for: AppDelegate.self).url(forResource: "path-configuration", withExtension: "json"))
        return PathConfiguration(sources: [.file(file)]).properties(for: try XCTUnwrap(URL(string: "https://magpieinventory.com\(path)")))
    }

    func testTheScanTabsPageIsPushedOntoTheTabSoTheScanTabStaysInView() throws {
        for path in ["/go/scan?open=1", "/o/acme/scan?open=1"] {
            let scan = try properties(path)
            XCTAssertEqual(scan["context"] as? String, "default", path)
            XCTAssertEqual(scan["pull_to_refresh_enabled"] as? Bool, false, path)
        }
    }

    func testOlderBuildsHandOffStaysAModal() throws {
        XCTAssertEqual(try properties("/go/scan")["context"] as? String, "modal")
    }
}
