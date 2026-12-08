import Foundation

/// One write to a label printer and the pause after it (ADR-063). The page builds them for the printer's model
/// (`lib/printers/phomemo.js`); the app only delivers them, in order, at the pace asked for.
struct PrinterWrite: Equatable, Sendable {
    let data: Data
    let delay: Duration
}

/// The page's "print" message: one label, already turned into the printer's commands.
struct LabelPrintRequest: Decodable {
    struct Write: Decodable {
        let data: String
        let delay: Int
    }

    static let supportedModels: Set<String> = [ "m110" ]

    let model: String
    let label: Int?
    let total: Int?
    let writes: [Write]

    func printerWrites() throws -> [PrinterWrite] {
        guard Self.supportedModels.contains(model) else { throw LabelPrinterError.unsupportedModel }
        return try writes.map { write in
            guard let data = Data(base64Encoded: write.data) else { throw LabelPrinterError.badData }
            return PrinterWrite(data: data, delay: .milliseconds(min(max(write.delay, 0), 5_000)))
        }
    }
}

enum LabelPrinterError: Error, Equatable {
    case badData, unsupportedModel, bluetoothOff, bluetoothDenied, bluetoothUnsupported
    case noPrinterFound, cancelled, couldNotConnect, notALabelPrinter, lostConnection

    /// What the page shows, in plain words.
    var message: String {
        switch self {
        case .badData: "The label couldn't be read. Try again."
        case .unsupportedModel: "This app can't print to that printer yet. Update Magpie and try again."
        case .bluetoothOff: "Bluetooth is off. Turn it on in Control Centre and try again."
        case .bluetoothDenied: "Magpie isn't allowed to use Bluetooth. Turn it on in Settings › Magpie."
        case .bluetoothUnsupported: "This device can't use Bluetooth printers."
        case .noPrinterFound: "No label printer found. Turn it on, keep it near this phone, and try again."
        case .cancelled: ""
        case .couldNotConnect: "Couldn't connect to the printer. Turn it off and on, then try again."
        case .notALabelPrinter: "That doesn't look like a Phomemo label printer. Choose another printer."
        case .lostConnection: "The printer disconnected. Keep it near this phone and try again."
        }
    }
}

/// A connection the label's bytes go through: the Bluetooth printer, or a fake in tests.
@MainActor
protocol PrinterLink: AnyObject {
    /// The most bytes one write can carry.
    var maximumWriteLength: Int { get }
    func write(_ data: Data) async throws
}

/// Sends a label's writes in order, splitting any write longer than the link takes, and waits the pause after each:
/// the M110 throws a job away when it all arrives at once.
@MainActor
enum LabelPrintJob {
    static func run(_ writes: [PrinterWrite], on link: PrinterLink,
                    pause: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) async throws {
        let limit = max(link.maximumWriteLength, 20)
        for write in writes {
            var start = write.data.startIndex
            while start < write.data.endIndex {
                let end = write.data.index(start, offsetBy: limit, limitedBy: write.data.endIndex) ?? write.data.endIndex
                try await link.write(write.data.subdata(in: start..<end))
                start = end
            }
            if write.delay > .zero { try await pause(write.delay) }
        }
    }
}
