@preconcurrency import HotwireNative
import UIKit
import WebKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        guard !AppConfig.isRunningTests else { return true }
        configureAppearance()
        configureHotwire()
        let sync = AppServices.shared.sync
        sync.registerBackgroundTask()
        sync.start()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    private func configureAppearance() {
        let navigation = UINavigationBarAppearance()
        navigation.configureWithOpaqueBackground()
        UINavigationBar.appearance().standardAppearance = navigation
        UINavigationBar.appearance().scrollEdgeAppearance = navigation
        let tabs = UITabBarAppearance()
        tabs.configureWithOpaqueBackground()
        UITabBar.appearance().standardAppearance = tabs
        UITabBar.appearance().scrollEdgeAppearance = tabs
        UITabBar.appearance().tintColor = AppConfig.themeColor
    }

    private func configureHotwire() {
        Hotwire.loadPathConfiguration(from: [
            .file(Bundle.main.url(forResource: "path-configuration", withExtension: "json")!),
            .server(AppConfig.pathConfigurationURL),
        ])
        Hotwire.config.applicationUserAgentPrefix = AppConfig.userAgentPrefix
        Hotwire.registerBridgeComponents([
            BarcodeScannerComponent.self,
            HapticsComponent.self,
            LabelPrinterComponent.self,
            OfflineQueueComponent.self,
            PrintComponent.self,
            ScanHeadComponent.self,
            SwipeBackComponent.self,
        ])
        Hotwire.config.defaultViewController = { url in MagpieWebViewController(url: url) }
        Hotwire.config.makeCustomWebView = { configuration in
            // iOS runs service workers in an app's web view only on its app-bound hosts (Info.plist), so counts are
            // kept for offline use only with this on. Links to other hosts open in Safari's view either way.
            configuration.limitsNavigationsToAppBoundDomains = AppConfig.limitsToAppBoundDomains
            let webView = WKWebView(frame: .zero, configuration: configuration)
            // The pages' background until each one paints, not white.
            webView.isOpaque = false
            webView.backgroundColor = AppConfig.canvasColor
            webView.scrollView.backgroundColor = AppConfig.canvasColor
            #if DEBUG
            webView.isInspectable = true
            #endif
            return webView
        }
        // "‹ Gloves": the previous screen's title, which the web back links showed (hidden in the app).
        Hotwire.config.backButtonDisplayMode = .default
        Hotwire.config.showDoneButtonOnModals = true
        Hotwire.config.makeCustomErrorView = { error, handler in
            MagpieErrorView(error: error, handler: handler)
        }
        #if DEBUG
        Hotwire.config.debugLoggingEnabled = true
        #endif
    }
}
