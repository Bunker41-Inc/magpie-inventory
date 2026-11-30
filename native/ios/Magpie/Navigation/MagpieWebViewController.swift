@preconcurrency import HotwireNative
import UIKit

/// Every web screen. Its background matches the pages' (Hotwire's default is white, which
/// flashed on every push, brightest in dark mode), and the first screen of each tab has a
/// search button in its title bar.
final class MagpieWebViewController: HotwireWebViewController {
    /// Set by the scene delegate: opens search in the current tab.
    static var openSearch: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppConfig.canvasColor
        visitableView.backgroundColor = AppConfig.canvasColor
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateSearchButton()
    }

    // After each page renders: a tab's first visit can be redirected to sign in.
    override func visitableDidRender() {
        super.visitableDidRender()
        renderedURL = visitableView.webView?.url
        updateSearchButton()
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

    /// A tab's first screen (not a modal), on an organization's page: not while signing in.
    private var showsSearch: Bool {
        guard let navigationController, navigationController.presentingViewController == nil,
              navigationController.viewControllers.first === self else { return false }
        return (renderedURL ?? currentVisitableURL).path.hasPrefix("/o/")
    }
}
