package ca.bunker41.magpie

import android.app.Application
import android.content.Context
import android.webkit.CookieManager
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import ca.bunker41.magpie.bridge.BarcodeScannerComponent
import ca.bunker41.magpie.bridge.HapticsComponent
import ca.bunker41.magpie.bridge.OfflineQueueComponent
import ca.bunker41.magpie.bridge.PrintComponent
import ca.bunker41.magpie.main.SessionChangeRouteDecisionHandler
import ca.bunker41.magpie.offline.AtomicTextFile
import ca.bunker41.magpie.offline.AttentionNotifier
import ca.bunker41.magpie.offline.ConnectivityMonitor
import ca.bunker41.magpie.offline.CredentialStore
import ca.bunker41.magpie.offline.KeystoreSecretStore
import ca.bunker41.magpie.offline.OfflineQueueStore
import ca.bunker41.magpie.offline.OfflineSync
import ca.bunker41.magpie.offline.OkHttpSyncTransport
import ca.bunker41.magpie.offline.ReplayEngine
import ca.bunker41.magpie.offline.ReplayScheduler
import ca.bunker41.magpie.web.MagpieWebFragment
import ca.bunker41.magpie.web.MagpieWebView
import dev.hotwire.core.bridge.BridgeComponentFactory
import dev.hotwire.core.bridge.KotlinXJsonConverter
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.logging.HotwireLogLevel
import dev.hotwire.core.turbo.config.PathConfiguration
import dev.hotwire.navigation.config.defaultFragmentDestination
import dev.hotwire.navigation.config.registerBridgeComponents
import dev.hotwire.navigation.config.registerFragmentDestinations
import dev.hotwire.navigation.config.registerRouteDecisionHandlers
import dev.hotwire.navigation.fragments.HotwireWebBottomSheetFragment
import dev.hotwire.navigation.routing.AppNavigationRouteDecisionHandler
import dev.hotwire.navigation.routing.BrowserTabRouteDecisionHandler
import dev.hotwire.navigation.routing.SystemNavigationRouteDecisionHandler
import java.io.File

class MagpieApplication : Application() {
    lateinit var offlineSync: OfflineSync
        private set
    lateinit var connectivity: ConnectivityMonitor
        private set

    override fun onCreate() {
        super.onCreate()
        configureHotwire()
        configureOfflineSync()
    }

    private fun configureHotwire() {
        Hotwire.config.jsonConverter = KotlinXJsonConverter()
        Hotwire.config.webViewDebuggingEnabled = BuildConfig.DEBUG
        Hotwire.config.logger.logLevel = if (BuildConfig.DEBUG) HotwireLogLevel.DEBUG else HotwireLogLevel.NONE
        // Adds "Magpie Android/<version>" after Hotwire Native's own user agent tokens.
        Hotwire.config.makeCustomWebView = { context -> MagpieWebView(context) }
        // Before any page loads, so the service worker's requests are the app's too (AppConfig.NATIVE_APP_COOKIE).
        CookieManager.getInstance().setCookie(AppConfig.baseUrl, AppConfig.NATIVE_APP_COOKIE)

        Hotwire.defaultFragmentDestination = MagpieWebFragment::class
        Hotwire.registerFragmentDestinations(MagpieWebFragment::class, HotwireWebBottomSheetFragment::class)
        Hotwire.registerBridgeComponents(
            BridgeComponentFactory("barcode-scanner", ::BarcodeScannerComponent),
            BridgeComponentFactory("haptics", ::HapticsComponent),
            BridgeComponentFactory("offline-queue", ::OfflineQueueComponent),
            BridgeComponentFactory("print", ::PrintComponent),
        )
        // Signing in or out starts every tab again (SessionChange); then Hotwire's own handlers, in their order.
        Hotwire.registerRouteDecisionHandlers(
            SessionChangeRouteDecisionHandler(),
            AppNavigationRouteDecisionHandler(),
            BrowserTabRouteDecisionHandler(),
            SystemNavigationRouteDecisionHandler(),
        )

        // Bundled rules are available immediately (and offline); the server copy replaces them
        // once downloaded and is cached for the next launch.
        Hotwire.loadPathConfiguration(
            context = this,
            location = PathConfiguration.Location(
                assetFilePath = AppConfig.PATH_CONFIGURATION_ASSET,
                remoteFileUrl = AppConfig.pathConfigurationUrl,
            ),
        )
    }

    private fun configureOfflineSync() {
        val store = OfflineQueueStore(AtomicTextFile(File(noBackupFilesDir, "offline/queue.json")))
        val credentials = CredentialStore(KeystoreSecretStore(this))
        val engine = ReplayEngine(
            store = store,
            credentials = credentials,
            transport = OkHttpSyncTransport(userAgent = AppConfig.userAgentToken),
            baseUrl = AppConfig.baseUrl,
        )
        val notifier = AttentionNotifier(this).also { it.createChannel() }
        lateinit var sync: OfflineSync
        connectivity = ConnectivityMonitor(this) { sync.requestReplay("connectivity regained", ignoreBackoff = true) }
        sync = OfflineSync(
            store = store,
            credentials = credentials,
            engine = engine,
            scheduler = ReplayScheduler(this),
            notifier = notifier,
            isOnline = { connectivity.isConnected() },
        )
        offlineSync = sync
        sync.start()
        connectivity.start()

        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) {
                sync.inForeground = true
                sync.requestReplay("app foreground")
            }

            override fun onStop(owner: LifecycleOwner) {
                sync.inForeground = false
            }
        })
    }

    companion object {
        fun from(context: Context): MagpieApplication = context.applicationContext as MagpieApplication
    }
}
