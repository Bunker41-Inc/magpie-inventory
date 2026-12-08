@preconcurrency import HotwireNative
import UIKit
import WebKit

/// web -> native "open" / "move" { x, y, width, height, radius } (page pixels), "trigger", "close";
/// native -> web replies to "open": { event: ready | pressed | read | miss | closed | error, code?, symbology?, error? }.
/// See docs/NATIVE.md and ADR-070.
final class ScanHeadComponent: BridgeComponent {
    override class var name: String { "scan-head" }

    private struct Reply: Encodable {
        var event: String
        var code: String?
        var symbology: String?
        var error: String?
    }

    private weak var head: ScanHeadView?

    override func onReceive(message: Message) {
        switch message.event {
        case "open":
            guard let placement: ScanHeadPlacement = message.data() else { return }
            open(at: placement)
        case "move":
            guard let placement: ScanHeadPlacement = message.data() else { return }
            head?.place(placement)
        case "trigger":
            head?.pull(pressed: false)
        case "close":
            closeHead()
        default:
            break
        }
    }

    override func onViewWillDisappear() {
        super.onViewWillDisappear()
        closeHead()
    }

    private func open(at placement: ScanHeadPlacement) {
        closeHead()
        guard let host = (delegate?.destination as? UIViewController)?.view, let webView = Self.webView(in: host) else {
            send(Reply(event: "error", error: "unavailable"))
            return
        }
        let view = ScanHeadView()
        view.onEvent = { [weak self] event in self?.handle(event) }
        // In the scroll view, at the window's page position: it moves with the page without being told.
        webView.scrollView.addSubview(view)
        view.place(placement)
        head = view
        view.start()
    }

    private func handle(_ event: ScanHeadView.Event) {
        switch event {
        case .ready: send(Reply(event: "ready"))
        case .pressed: send(Reply(event: "pressed"))
        case .read(let scanned): send(Reply(event: "read", code: scanned.code, symbology: scanned.symbology.rawValue))
        case .miss: send(Reply(event: "miss"))
        case .closed:
            closeHead()
            send(Reply(event: "closed"))
        case .error(let error):
            closeHead()
            send(Reply(event: "error", error: error))
        }
    }

    private func closeHead() {
        guard let head else { return }
        head.stop()
        head.removeFromSuperview()
        self.head = nil
    }

    private func send(_ payload: Reply) {
        reply(to: "open", with: payload)
    }

    private static func webView(in view: UIView) -> WKWebView? {
        if let webView = view as? WKWebView { return webView }
        for subview in view.subviews {
            if let found = webView(in: subview) { return found }
        }
        return nil
    }
}
