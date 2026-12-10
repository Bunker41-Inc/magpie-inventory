@preconcurrency import HotwireNative
import UIKit
import WebKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    private let baseURL = AppConfig.baseURL
    private let navigatorDelegate = MagpieNavigatorDelegate()
    private lazy var tabBarController = HotwireTabBarController(navigatorDelegate: navigatorDelegate, lazyLoadTabs: true)
    private var tabInterceptor: ScanTabInterceptor?
    private let tabs = HotwireTab.magpieTabs(baseURL: AppConfig.baseURL)

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        self.window = window
        window.tintColor = AppConfig.themeColor
        window.makeKeyAndVisible()

        if AppConfig.isRunningTests {
            window.rootViewController = UIViewController()
            return
        }

        window.rootViewController = tabBarController
        IPadSidebar.configure(tabBarController)
        tabBarController.load(tabs)
        IPadSidebar.fixTabs(tabBarController)
        applyTabsShown(animated: false)
        let interceptor = ScanTabInterceptor(tabBarController: tabBarController, tabs: tabs) { [weak self] in
            self?.presentScanner()
        }
        tabInterceptor = interceptor
        navigatorDelegate.tabBarController = tabBarController
        navigatorDelegate.onSessionChange = { [weak self] in self?.restartTabs() }
        MagpieWebViewController.openSearch = { [weak self] in
            guard let self else { return }
            tabBarController.activeNavigator.route(baseURL.appendingPathComponent("go/search"))
        }
        MagpieWebViewController.tabRootRendered = { [weak self] url in self?.tabRootRendered(url) }

        AppServices.shared.sync.onAttention = { [weak self] entries in
            let count = entries.count
            let text = count == 1
                ? "An offline change couldn't be applied: \(entries[0].message)"
                : "\(count) offline changes couldn't be applied. Review them in the app."
            Banner.show(text, in: self?.window)
        }
        // The widgets (ADR-059): the count of changes waiting after each replay, the server's numbers after a
        // background refresh.
        if !AppConfig.isRunningTests {
            AppServices.shared.sync.onReplayed = { Task { await WidgetSnapshotWriter.shared.updatePending() } }
            AppServices.shared.sync.onBackgroundRefresh = { await WidgetSnapshotWriter.shared.refresh(force: true) }
        }

        if let url = connectionOptions.urlContexts.first?.url { route(deepLink: url) }
        if let activity = connectionOptions.userActivities.first(where: { $0.activityType == NSUserActivityTypeBrowsingWeb }),
           let url = activity.webpageURL {
            route(deepLink: url)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        if let url = URLContexts.first?.url { route(deepLink: url) }
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        if userActivity.activityType == NSUserActivityTypeBrowsingWeb, let url = userActivity.webpageURL {
            route(deepLink: url)
        }
    }

    /// Rotating, or resizing in Split View: the iPad sidebar shows when there's room (`IPadSidebar`).
    func windowScene(_ windowScene: UIWindowScene, didUpdate previousCoordinateSpace: any UICoordinateSpace,
                     interfaceOrientation previousInterfaceOrientation: UIInterfaceOrientation,
                     traitCollection previousTraitCollection: UITraitCollection) {
        guard !AppConfig.isRunningTests else { return }
        IPadSidebar.update(tabBarController, width: windowScene.coordinateSpace.bounds.width, tabsShown: tabsShown)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        guard !AppConfig.isRunningTests else { return }
        AppServices.shared.sync.trigger()
        Task { await WidgetSnapshotWriter.shared.refresh() }
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        guard !AppConfig.isRunningTests else { return }
        AppServices.shared.sync.scheduleBackgroundTask()
    }

    // MARK: Signing in and out

    /// Starts every tab again on Home, as at launch (see `SessionChange`). New navigators get
    /// new web views; they share the cookie store, so they open signed in (or out).
    private func restartTabs() {
        tabBarController.dismiss(animated: false)
        if #available(iOS 18.0, *) {
            tabBarController.selectedTab = tabBarController.tabs.first
        } else {
            tabBarController.selectedIndex = 0
        }
        tabBarController.load(tabs)
        IPadSidebar.fixTabs(tabBarController)
        applyTabsShown(animated: false)
    }

    // MARK: The tab bar while signed out

    /// Signed out, every tab would open the sign-in page, so the tab bar (the sidebar on iPad) is hidden until a
    /// tab's first page lands in an organization (`SessionChange.showsTabs`). The answer is kept for the next
    /// launch so the bar doesn't flash in or out; a new install starts signed out, so without one it's hidden.
    private static let tabsShownKey = "tabsShown"
    private var tabsShown = UserDefaults.standard.object(forKey: SceneDelegate.tabsShownKey) as? Bool ?? false

    private func tabRootRendered(_ url: URL) {
        guard let shown = SessionChange.showsTabs(firstPage: url, baseURL: baseURL), shown != tabsShown else { return }
        tabsShown = shown
        UserDefaults.standard.set(shown, forKey: Self.tabsShownKey)
        applyTabsShown(animated: true)
    }

    private func applyTabsShown(animated: Bool) {
        if #available(iOS 18.0, *) {
            tabBarController.setTabBarHidden(!tabsShown, animated: animated)
        } else {
            tabBarController.tabBar.isHidden = !tabsShown
        }
        if let width = window?.windowScene?.coordinateSpace.bounds.width {
            IPadSidebar.update(tabBarController, width: width, tabsShown: tabsShown)
        }
    }

    // MARK: Deep links

    private func route(deepLink url: URL) {
        guard let destination = DeepLinkRouter.destination(for: url, baseURL: baseURL) else { return }
        tabBarController.activeNavigator.route(destination)
    }

    // MARK: Scan tab

    /// The Scan tab pulls the trigger of the scanner head on screen: the counter's while counting one at a time
    /// (ADR-070), or the Scan page's. With none on screen it opens the Scan page with its camera opening (ADR-081),
    /// on the tab you're on (path configuration: `?open=1` isn't a modal), so the Scan tab stays in view and pulls the
    /// page's trigger from then on, as the side buttons do. The page looks codes up and shows what they are; no
    /// business logic lives here. Builds before 33 present the full-screen scanner here and hand the code to `/go/scan`
    /// (`scanner:external`), which the page still takes (docs/NATIVE.md).
    private func presentScanner() {
        let navigator = tabBarController.activeNavigator
        let webView = navigator.activeWebView
        Task { @MainActor [weak self] in
            if let pulled = try? await webView.evaluateJavaScript("window.MagpieScanHeadPull?.() === true") as? Bool, pulled { return }
            guard let self else { return }
            navigator.route(ScanPage.url(from: webView.url, baseURL: baseURL))
        }
    }
}

/// Wraps the tab bar's delegate so selecting the Scan tab runs a native action instead of switching tabs.
@MainActor
final class ScanTabInterceptor: NSObject, UITabBarControllerDelegate {
    private weak var tabBarController: UITabBarController?
    private let original: UITabBarControllerDelegate?
    private let tabs: [HotwireTab]
    private let onScan: () -> Void

    init(tabBarController: UITabBarController, tabs: [HotwireTab], onScan: @escaping () -> Void) {
        self.tabBarController = tabBarController
        self.original = tabBarController.delegate
        self.tabs = tabs
        self.onScan = onScan
        super.init()
        tabBarController.delegate = self
        objc_setAssociatedObject(tabBarController, &Self.key, self, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private static nonisolated(unsafe) var key: UInt8 = 0

    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        if let index = tabBarController.viewControllers?.firstIndex(of: viewController),
           tabs.indices.contains(index), tabs[index].id == HotwireTab.scanTabID {
            onScan()
            return false
        }
        return true
    }

    @available(iOS 18.0, *)
    func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        if tab.identifier == HotwireTab.scanTabID {
            onScan()
            return false
        }
        return true
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        original?.tabBarController?(tabBarController, didSelect: viewController)
    }

    @available(iOS 18.0, *)
    func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
        original?.tabBarController?(tabBarController, didSelectTab: selectedTab, previousTab: previousTab)
    }
}

@MainActor
final class MagpieNavigatorDelegate: NSObject {
    weak var tabBarController: HotwireTabBarController?
    var onSessionChange: (() -> Void)?
}

extension MagpieNavigatorDelegate: @preconcurrency NavigatorDelegate {
    func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
        if SessionChange.restartsTabs(from: navigator.activeWebView.url, to: proposal.url, baseURL: AppConfig.baseURL) {
            // Not from inside this navigator's own routing: restarting replaces it.
            Task { @MainActor [weak self] in self?.onSessionChange?() }
            return .reject
        }
        return .accept
    }

    func visitableDidFailRequest(_ visitable: any Visitable, error: HotwireNativeError, retryHandler: RetryBlock?) {
        if case .http(.client(.unauthorized)) = error, let navigator = tabBarController?.activeNavigator {
            navigator.pop(animated: false)
            navigator.route(AppConfig.baseURL.appendingPathComponent("users/sign_in"))
            return
        }
        (visitable as? ErrorPresenter)?.presentError(error, retryHandler: retryHandler)
    }
}
