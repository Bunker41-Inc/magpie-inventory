@preconcurrency import HotwireNative
import UIKit

/// web -> native "scan" { mode, continuous, title }; replies per docs/NATIVE.md.
final class BarcodeScannerComponent: BridgeComponent {
    override class var name: String { "barcode-scanner" }

    private struct ScanRequest: Decodable {
        var mode: String?
        var continuous: Bool?
        var title: String?
    }

    private struct ScanReply: Encodable {
        var code: String?
        var symbology: String?
        var cancelled: Bool?
        var error: String?
    }

    private weak var scanner: ScannerViewController?

    override func onReceive(message: Message) {
        guard message.event == "scan", scanner == nil else { return }
        let request: ScanRequest = message.data() ?? ScanRequest()
        guard let host = delegate?.destination as? UIViewController else { return }

        let options = ScannerViewController.Options(title: request.title ?? "Scan", continuous: request.continuous ?? false)
        let vc = ScannerViewController(options: options)
        vc.onCode = { [weak self] scanned in
            self?.send(ScanReply(code: scanned.code, symbology: scanned.symbology.rawValue))
        }
        vc.onCancel = { [weak self] in self?.send(ScanReply(cancelled: true)) }
        vc.onFailure = { [weak self] failure in self?.send(ScanReply(error: failure.rawValue)) }
        scanner = vc
        ScannerPresenter.present(vc, from: host)
    }

    private func send(_ payload: ScanReply) {
        reply(to: "scan", with: payload)
    }
}

@MainActor
enum ScannerPresenter {
    static func present(_ scanner: ScannerViewController, from host: UIViewController) {
        var top = host
        while let presented = top.presentedViewController { top = presented }
        scanner.modalPresentationStyle = .fullScreen
        top.present(scanner, animated: true)
    }
}
