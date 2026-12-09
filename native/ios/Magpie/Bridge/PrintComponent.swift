@preconcurrency import HotwireNative
import UIKit

/// web → native "print" { title }
/// The system print sheet for the page on screen (docs/NATIVE.md): window.print() does nothing in the app's web view.
/// The page's print styles apply, as when printing from a browser.
final class PrintComponent: BridgeComponent {
    override class var name: String { "print" }

    private struct PrintRequest: Decodable { let title: String? }

    override func onReceive(message: Message) {
        guard message.event == "print" else { return }
        let request: PrintRequest? = message.data()
        Task { @MainActor [weak self] in self?.printPage(title: request?.title) }
    }

    /// The name the print job goes by in the print queue: the page's title, else "Magpie".
    nonisolated static func jobName(_ title: String?) -> String {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Magpie" : trimmed
    }

    @MainActor private func printPage(title: String?) {
        guard let host = delegate?.destination as? UIViewController,
              let webView = (host as? Visitable)?.visitableView.webView else { return }
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = Self.jobName(title)
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printFormatter = webView.viewPrintFormatter()
        if host.traitCollection.userInterfaceIdiom == .pad {
            // A popover on iPad, from the top of the page, where the Print button is.
            let anchor = CGRect(x: host.view.bounds.midX, y: host.view.safeAreaInsets.top + 44, width: 0, height: 0)
            controller.present(from: anchor, in: host.view, animated: true)
        } else {
            controller.present(animated: true)
        }
    }
}
