package com.example.magpie

import android.app.Application
import android.content.Context
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import com.example.magpie.bridge.BarcodeScannerComponent
import com.example.magpie.bridge.HapticsComponent
import com.example.magpie.bridge.OfflineQueueComponent
import com.example.magpie.offline.AtomicTextFile
import com.example.magpie.offline.AttentionNotifier
import com.example.magpie.offline.ConnectivityMonitor
import com.example.magpie.offline.CredentialStore
import com.example.magpie.offline.KeystoreSecretStore
import com.example.magpie.offline.OfflineQueueStore
import com.example.magpie.offline.OfflineSync
import com.example.magpie.offline.OkHttpSyncTransport
import com.example.magpie.offline.ReplayEngine
import com.example.magpie.offline.ReplayScheduler
import com.example.magpie.web.MagpieWebFragment
import com.example.magpie.web.MagpieWebView
import dev.hotwire.core.bridge.BridgeComponentFactory
import dev.hotwire.core.bridge.KotlinXJsonConverter
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.logging.HotwireLogLevel
import dev.hotwire.core.turbo.config.PathConfiguration
import dev.hotwire.navigation.config.defaultFragmentDestination
import dev.hotwire.navigation.config.registerBridgeComponents
import dev.hotwire.navigation.config.registerFragmentDestinations
import dev.hotwire.navigation.fragments.HotwireWebBottomSheetFragment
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

        Hotwire.defaultFragmentDestination = MagpieWebFragment::class
        Hotwire.registerFragmentDestinations(MagpieWebFragment::class, HotwireWebBottomSheetFragment::class)
        Hotwire.registerBridgeComponents(
            BridgeComponentFactory("barcode-scanner", ::BarcodeScannerComponent),
            BridgeComponentFactory("haptics", ::HapticsComponent),
            BridgeComponentFactory("offline-queue", ::OfflineQueueComponent),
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
