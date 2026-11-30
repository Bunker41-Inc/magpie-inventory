import AVFoundation
import Foundation
import Vision

/// Shared symbology vocabulary (docs/NATIVE.md). Plain Swift, no UIKit.
enum ScanSymbology: String, CaseIterable, Sendable {
    case qrCode = "qr_code"
    case code128 = "code_128"
    case code39 = "code_39"
    case code93 = "code_93"
    case ean13 = "ean_13"
    case ean8 = "ean_8"
    case upcA = "upc_a"
    case upcE = "upc_e"
    case itf = "itf"
    case dataMatrix = "data_matrix"
    case pdf417 = "pdf_417"
    case aztec = "aztec"
    case codabar = "codabar"

    /// Vision (VisionKit DataScanner) symbologies we request, with their mapping.
    private static let visionMap: [(VNBarcodeSymbology, ScanSymbology)] = [
        (.qr, .qrCode),
        (.code128, .code128),
        (.code39, .code39), (.code39Checksum, .code39), (.code39FullASCII, .code39), (.code39FullASCIIChecksum, .code39),
        (.code93, .code93), (.code93i, .code93),
        (.ean13, .ean13), (.ean8, .ean8), (.upce, .upcE),
        (.i2of5, .itf), (.i2of5Checksum, .itf), (.itf14, .itf),
        (.dataMatrix, .dataMatrix),
        (.pdf417, .pdf417), (.microPDF417, .pdf417),
        (.aztec, .aztec),
        (.codabar, .codabar),
    ]

    private static let avMap: [(AVMetadataObject.ObjectType, ScanSymbology)] = [
        (.qr, .qrCode),
        (.code128, .code128),
        (.code39, .code39), (.code39Mod43, .code39),
        (.code93, .code93),
        (.ean13, .ean13), (.ean8, .ean8), (.upce, .upcE),
        (.interleaved2of5, .itf), (.itf14, .itf),
        (.dataMatrix, .dataMatrix),
        (.pdf417, .pdf417), (.microPDF417, .pdf417),
        (.aztec, .aztec),
    ]

    static var visionSymbologies: [VNBarcodeSymbology] { visionMap.map(\.0) }
    static var avObjectTypes: [AVMetadataObject.ObjectType] { avMap.map(\.0) }

    init?(vision symbology: VNBarcodeSymbology) {
        guard let match = Self.visionMap.first(where: { $0.0 == symbology }) else { return nil }
        self = match.1
    }

    init?(av type: AVMetadataObject.ObjectType) {
        guard let match = Self.avMap.first(where: { $0.0 == type }) else { return nil }
        self = match.1
    }
}

struct ScannedCode: Equatable, Sendable {
    let code: String
    let symbology: ScanSymbology

    /// Both Vision and AVFoundation report UPC-A as EAN-13 with a leading zero.
    /// Normalize it to the shared `upc_a` vocabulary with the 12-digit value.
    static func normalized(code: String, symbology: ScanSymbology) -> ScannedCode {
        if symbology == .ean13, code.count == 13, code.hasPrefix("0"), code.allSatisfy(\.isASCIIDigit) {
            return ScannedCode(code: String(code.dropFirst()), symbology: .upcA)
        }
        return ScannedCode(code: code, symbology: symbology)
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
