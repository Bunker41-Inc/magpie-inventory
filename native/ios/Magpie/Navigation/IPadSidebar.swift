import UIKit

/// On iPad (ADR-061), the tabs become a sidebar when there's room for it beside the pages (landscape, or a large iPad
/// at full width) and the floating tab bar when there isn't (portrait, Split View, Slide Over). The web pages hide
/// their own sidebar inside the app, so without this an iPad in landscape had no side navigation at all, only the
/// tab bar along the top. iPhone is unchanged.
@MainActor
enum IPadSidebar {
    /// Narrower than this, the sidebar would squeeze the pages into a phone's width.
    static let minimumWidth: CGFloat = 1000

    /// Whether the sidebar shows at this window width.
    static func showsSidebar(atWidth width: CGFloat) -> Bool { width >= minimumWidth }

    /// Turns on the sidebar style for an iPad. iOS 17 keeps the bottom tab bar it always had.
    static func configure(_ controller: UITabBarController, idiom: UIUserInterfaceIdiom = UIDevice.current.userInterfaceIdiom) {
        guard idiom == .pad, #available(iOS 18.0, *) else { return }
        controller.mode = .tabSidebar
    }

    /// After the tabs are loaded (at launch and after signing in or out): the five tabs stay as they are, so the
    /// sidebar has no Edit button for hiding or reordering them.
    static func fixTabs(_ controller: UITabBarController) {
        guard #available(iOS 18.0, *), controller.mode == .tabSidebar else { return }
        for tab in controller.tabs {
            tab.preferredPlacement = .fixed
            tab.allowsHiding = false
        }
    }

    /// Shows or hides the sidebar for the window's width, and hides it while the tabs are (signed out, when every
    /// tab would open the sign-in page). Someone can still open or close it themselves; the next rotation or resize
    /// sets it again.
    static func update(_ controller: UITabBarController, width: CGFloat, tabsShown: Bool = true) {
        guard #available(iOS 18.0, *), controller.mode == .tabSidebar else { return }
        let hidden = !tabsShown || !showsSidebar(atWidth: width)
        if controller.sidebar.isHidden != hidden { controller.sidebar.isHidden = hidden }
    }
}
