@preconcurrency import HotwireNative
import UIKit

/// Every web screen. Its background matches the pages' (Hotwire's default is white, which
/// flashed on every push, brightest in dark mode), the first screen of each tab has a
/// search button in its title bar, and says where its page landed, for the tab bar.
final class MagpieWebViewController: HotwireWebViewController {
    /// Set by the scene delegate: opens search in the current tab.
    static var openSearch: (() -> Void)?

    /// Set by the scene delegate: where a tab's first page landed, after any redirect, so the tab bar can hide
    /// while signed out (`SessionChange.showsTabs`).
    static var tabRootRendered: ((URL) -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppConfig.canvasColor
        visitableView.backgroundColor = AppConfig.canvasColor
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateSearchButton()
    }

    // Not in viewWillAppear: coming back to this screen with a swipe, turning the swipe off would cancel it.
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Self.setSwipeBackFromContent(swipesBackFromContent, in: navigationController)
    }

    // The navigation controller is shared, so the next screen gets the swipe back.
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        Self.setSwipeBackFromContent(true, in: navigationController)
    }

    /// Off while this screen's page has a control that's dragged sideways, the counter's thumbwheel
    /// (SwipeBackComponent). Only the swipe from anywhere on the screen: the edge swipe and back button still work.
    var swipesBackFromContent = true {
        didSet {
            guard viewIfLoaded?.window != nil, navigationController?.topViewController === self else { return }
            Self.setSwipeBackFromContent(swipesBackFromContent, in: navigationController)
        }
    }

    /// The swipe back from anywhere on the screen, which iOS 26 added. Earlier versions only have the edge swipe.
    static func setSwipeBackFromContent(_ enabled: Bool, in navigationController: UINavigationController?) {
        guard #available(iOS 26, *) else { return }
        navigationController?.interactiveContentPopGestureRecognizer?.isEnabled = enabled
    }

    // After each page renders: a tab's first visit can be redirected to sign in.
    override func visitableDidRender() {
        super.visitableDidRender()
        renderedURL = visitableView.webView?.url
        updateSearchButton()
        if isTabRoot, let renderedURL { Self.tabRootRendered?(renderedURL) }
    }

    /// Where this screen's page ended up, after any redirect. (While another screen is on top,
    /// the shared web view belongs to that one.)
    private var renderedURL: URL?

    private lazy var searchButton: UIBarButtonItem = {
        let button = UIBarButtonItem(image: UIImage(systemName: "magnifyingglass"),
                                     primaryAction: UIAction { _ in Self.openSearch?() })
        button.accessibilityLabel = "Search"
        return button
    }()

    private func updateSearchButton() {
        if showsSearch {
            if navigationItem.rightBarButtonItem == nil { navigationItem.rightBarButtonItem = searchButton }
        } else if navigationItem.rightBarButtonItem === searchButton {
            navigationItem.rightBarButtonItem = nil
        }
    }

    /// A tab's first screen, not a modal.
    private var isTabRoot: Bool {
        guard let navigationController else { return false }
        return navigationController.presentingViewController == nil && navigationController.viewControllers.first === self
    }

    /// A tab's first screen, on an organization's page: not while signing in.
    private var showsSearch: Bool {
        isTabRoot && (renderedURL ?? currentVisitableURL).path.hasPrefix("/o/")
    }
}
