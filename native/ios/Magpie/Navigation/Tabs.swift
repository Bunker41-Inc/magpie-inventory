@preconcurrency import HotwireNative
import UIKit

extension HotwireTab {
    static let scanTabID = "scan"

    static func magpieTabs(baseURL: URL) -> [HotwireTab] {
        func tab(_ id: String, _ title: String, _ symbol: String, _ path: String) -> HotwireTab {
            HotwireTab(id: id, title: title, image: UIImage(systemName: symbol), url: baseURL.appendingPathComponent(path))
        }
        return [
            tab("home", "Home", "house", "go/home"),
            tab("items", "Items", "shippingbox", "go/items"),
            // Native action: selection is intercepted, so this URL is never loaded as a tab.
            tab(scanTabID, "Scan", "barcode.viewfinder", "go/scan"),
            tab("counts", "Counts", "checklist", "go/counts"),
            tab("more", "More", "ellipsis", "go/more"),
        ]
    }
}
