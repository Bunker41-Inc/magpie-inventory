@preconcurrency import HotwireNative
import QuickLook
import UIKit

/// web → native "print" { model, label, total, writes: [{ data: base64, delay: ms }] } → reply { ok, error?, cancelled? }
/// web → native "forget" {}
/// web → native "pdf" { name, data: base64 } → shown in the system's preview (Print, Share); reply { ok }
/// Prints labels on a Bluetooth label printer (ADR-063, docs/NATIVE.md). The page builds each label's bytes; this
/// only delivers them through `BluetoothLabelPrinter`, asking which printer the first time.
final class LabelPrinterComponent: BridgeComponent {
    override class var name: String { "label-printer" }

    private struct PDFDocument: Decodable {
        let name: String
        let data: String
    }

    /// Kept while the preview is open: QuickLook holds its data source weakly.
    @MainActor private static var previewSource: PreviewSource?

    private struct Reply: Encodable {
        var ok: Bool
        var error: String?
        var cancelled: Bool?
    }

    override func onReceive(message: Message) {
        switch message.event {
        case "print":
            let request: LabelPrintRequest? = message.data()
            Task { @MainActor [weak self] in await self?.printLabel(request) }
        case "forget":
            Task { @MainActor in BluetoothLabelPrinter.shared.forget() }
        case "pdf":
            let document: PDFDocument? = message.data()
            Task { @MainActor [weak self] in await self?.preview(document) }
        default:
            break
        }
    }

    @MainActor
    private func printLabel(_ request: LabelPrintRequest?) async {
        let printer = BluetoothLabelPrinter.shared
        printer.choose = { [weak self] candidates in await self?.chooseFrom(candidates) }
        do {
            guard let request else { throw LabelPrinterError.badData }
            try await printer.print(request.printerWrites())
            _ = try? await reply(to: "print", with: Reply(ok: true))
        } catch let error as LabelPrinterError {
            _ = try? await reply(to: "print", with: Reply(ok: false, error: error.message, cancelled: error == .cancelled ? true : nil))
        } catch {
            _ = try? await reply(to: "print", with: Reply(ok: false, error: LabelPrinterError.lostConnection.message))
        }
    }

    /// The printers nearby, Phomemo ones first, as an action sheet (a popover on iPad).
    @MainActor
    private func chooseFrom(_ candidates: [BluetoothLabelPrinter.Candidate]) async -> UUID? {
        guard var host = delegate?.destination as? UIViewController else { return nil }
        while let presented = host.presentedViewController { host = presented }
        return await withCheckedContinuation { continuation in
            let sheet = UIAlertController(title: "Choose your label printer", message: "Magpie remembers it for next time.", preferredStyle: .actionSheet)
            for candidate in candidates.prefix(12) {
                sheet.addAction(UIAlertAction(title: candidate.name, style: .default) { _ in continuation.resume(returning: candidate.id) })
            }
            sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in continuation.resume(returning: nil) })
            if let popover = sheet.popoverPresentationController {
                popover.sourceView = host.view
                popover.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            host.present(sheet, animated: true)
        }
    }

    /// A label PDF in the system's preview, with Print and Share. Loading it into the web view instead leaves the
    /// page behind it unable to respond (ADR-063).
    @MainActor
    private func preview(_ document: PDFDocument?) async {
        guard let document, let data = Data(base64Encoded: document.data), var host = delegate?.destination as? UIViewController else {
            _ = try? await reply(to: "pdf", with: Reply(ok: false, error: LabelPrinterError.badData.message))
            return
        }
        let name = document.name.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name.hasSuffix(".pdf") ? name : "\(name).pdf")
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            _ = try? await reply(to: "pdf", with: Reply(ok: false, error: "The PDF couldn't be saved on this phone."))
            return
        }
        while let presented = host.presentedViewController { host = presented }
        let source = PreviewSource(url: url)
        Self.previewSource = source
        let preview = QLPreviewController()
        preview.dataSource = source
        host.present(preview, animated: true)
        _ = try? await reply(to: "pdf", with: Reply(ok: true))
    }
}

/// One file for QuickLook.
private final class PreviewSource: NSObject, QLPreviewControllerDataSource {
    let url: URL
    init(url: URL) { self.url = url }
    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
}
