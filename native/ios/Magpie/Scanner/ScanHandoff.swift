import Foundation

/// Builds the script that hands a native Scan-tab result to the web scanner controller.
/// The web page owns the lookup and navigation; no business logic here.
///
/// It waits for `data-scanner-ready`, which the controller sets in connect(): the page's
/// markup arrives before its JavaScript, and an event sent before then is lost.
enum ScanHandoff {
    static func script(code: String, symbology: String, mode: String = "lookup") -> String {
        let detail: [String: String] = ["code": code, "symbology": symbology, "mode": mode]
        let data = (try? JSONSerialization.data(withJSONObject: detail, options: [.sortedKeys])) ?? Data("{}".utf8)
        let json = String(decoding: data, as: UTF8.self)
        return """
        (function () {
          if (!document.querySelector('[data-scanner-ready]')) { return false; }
          window.dispatchEvent(new CustomEvent("scanner:external", { detail: \(json) }));
          return true;
        })()
        """
    }
}
