package com.example.magpie.main

import android.content.Intent
import android.os.Bundle
import android.view.View
import androidx.activity.OnBackPressedCallback
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import com.example.magpie.AppConfig
import com.example.magpie.BuildConfig
import com.example.magpie.MagpieApplication
import com.example.magpie.R
import com.example.magpie.offline.MutationOutcome
import com.example.magpie.offline.QueueSnapshot
import com.google.android.material.bottomnavigation.BottomNavigationView
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import com.google.android.material.snackbar.Snackbar
import dev.hotwire.core.turbo.webview.WebViewInfo
import dev.hotwire.core.turbo.webview.WebViewVersionCompatibility
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.Navigator
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.util.applyDefaultImeWindowInsets
import kotlinx.coroutines.launch

class MainActivity : HotwireActivity() {
    private lateinit var tabs: TabsController
    private lateinit var bottomNav: BottomNavigationView
    private var pendingDeepLink: String? = null
    private var deepLinkAttempts = 0
    private var banner: Snackbar? = null
    private var bannerKey: String? = null

    /**
     * Lower priority than Hotwire's own back callback (which pops the current tab's stack and
     * is only enabled when there is something to pop): at a tab's root, Back returns to Home.
     */
    private val backToHome = object : OnBackPressedCallback(false) {
        override fun handleOnBackPressed() = tabs.select(MagpieTab.HOME)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        findViewById<View>(R.id.root).applyDefaultImeWindowInsets()

        bottomNav = findViewById(R.id.bottom_nav)
        tabs = TabsController(
            activity = this,
            bottomNav = bottomNav,
            onScan = ::startLookupScan,
            onTabChanged = { backToHome.isEnabled = it != MagpieTab.HOME },
        )
        onBackPressedDispatcher.addCallback(backToHome)
        val initialTab = savedInstanceState?.getString(STATE_TAB)?.let { runCatching { MagpieTab.valueOf(it) }.getOrNull() }
        tabs.start(initialTab ?: MagpieTab.HOME)

        if (savedInstanceState == null) handleDeepLink(intent)
        observeOfflineQueue()

        WebViewVersionCompatibility.displayUpdateDialogIfOutdated(this, WebViewInfo.REQUIRED_WEBVIEW_VERSION)
    }

    override fun navigatorConfigurations(): List<NavigatorConfiguration> = MagpieTab.navigatorConfigurations

    override fun onNavigatorReady(navigator: Navigator) {
        tabs.onNavigatorReady(navigator)
        // Called while the start destination is still being attached (before its onCreate), so
        // routing synchronously here would crash inside Hotwire: deliver on a later frame.
        window.decorView.post { deliverPendingDeepLink() }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleDeepLink(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString(STATE_TAB, tabs.selected.name)
    }

    // ---- Scan tab -------------------------------------------------------------

    /**
     * Opens the native scanner in `lookup` mode *through the web bridge*: the current page's
     * `barcode-scanner` controller sends "scan" to [com.example.magpie.bridge.BarcodeScannerComponent],
     * and the reply becomes the web's `scanner:external` event, which the page's scanner
     * controller looks up on the server and navigates from. The native side never decides what
     * a code means. Pages without the bridge (signed out, outside an organization, still
     * loading) fall back to visiting `/go/scan`.
     */
    private fun startLookupScan() {
        val navigator = tabs.navigatorFor(tabs.selected) ?: run {
            delegate.currentNavigator?.route(AppConfig.url("/go/scan"))
            return
        }
        navigator.session.webView.evaluateJavascript(SCAN_LOOKUP_JS) { result ->
            if (result != "true") navigator.route(AppConfig.url("/go/scan"))
        }
    }

    // ---- Deep links -------------------------------------------------------------

    private fun handleDeepLink(intent: Intent?) {
        if (intent?.action != Intent.ACTION_VIEW) return
        val link = intent.dataString ?: return
        val url = DeepLinks.resolve(link, AppConfig.baseUrl, BuildConfig.APP_LINK_HOST) ?: return
        pendingDeepLink = url
        deepLinkAttempts = 0
        deliverPendingDeepLink()
    }

    private fun deliverPendingDeepLink() {
        val url = pendingDeepLink ?: return
        val navigator = delegate.currentNavigator
        val destinationStarted = navigator?.currentDestination?.fragment?.lifecycle?.currentState
            ?.isAtLeast(Lifecycle.State.STARTED) == true
        if (navigator != null && navigator.isReady() && destinationStarted) {
            pendingDeepLink = null
            navigator.route(url)
        } else if (deepLinkAttempts++ < 50) {
            // The tab's navigator is still starting (cold launch): try again shortly.
            window.decorView.postDelayed({ deliverPendingDeepLink() }, 100)
        }
    }

    // ---- Offline queue banners ----------------------------------------------------

    private fun observeOfflineQueue() {
        val store = MagpieApplication.from(this).offlineSync.store
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                store.snapshots.collect { render(it) }
            }
        }
    }

    private fun render(snapshot: QueueSnapshot) {
        when {
            snapshot.unseenAttention > 0 -> showBanner(
                key = "attention:${snapshot.unseenAttention}",
                text = resources.getQuantityString(R.plurals.offline_attention, snapshot.unseenAttention, snapshot.unseenAttention),
                action = getString(R.string.offline_review),
            ) { showAttentionDialog() }

            snapshot.signInRequired && snapshot.pending > 0 -> showBanner(
                key = "signin:${snapshot.pending}",
                text = resources.getQuantityString(R.plurals.offline_sign_in_required, snapshot.pending, snapshot.pending),
                action = getString(R.string.offline_sign_in),
            ) {
                // Reloading a signed-in page makes the web view register a fresh device token
                // (the native `status` reply says configured=false); otherwise Rails shows sign-in.
                delegate.currentNavigator?.currentDestination?.refresh(displayProgress = true)
            }

            else -> {
                banner?.dismiss()
                banner = null
                bannerKey = null
            }
        }
    }

    private fun showBanner(key: String, text: String, action: String, onAction: () -> Unit) {
        if (bannerKey == key && banner?.isShownOrQueued == true) return
        banner?.dismiss()
        bannerKey = key
        banner = Snackbar.make(findViewById(R.id.root), text, Snackbar.LENGTH_INDEFINITE).apply {
            anchorView = bottomNav
            // Re-position when the bar is laid out/hidden (the first banner can appear before layout).
            isAnchorViewLayoutListenerEnabled = true
            setAction(action) { onAction() }
            show()
        }
    }

    private fun showAttentionDialog() {
        val sync = MagpieApplication.from(this).offlineSync
        val items = sync.store.state().attention.filter { !it.seen }
        val message = items.joinToString("\n\n") { item ->
            val label = getString(
                if (item.status == MutationOutcome.CONFLICT) R.string.offline_attention_conflict else R.string.offline_attention_rejected
            )
            "$label · ${item.type}\n${item.message ?: item.code ?: item.id}"
        }
        MaterialAlertDialogBuilder(this)
            .setTitle(R.string.offline_attention_dialog_title)
            .setMessage(message)
            .setPositiveButton(R.string.offline_attention_dismiss) { _, _ -> sync.acknowledgeAttention() }
            .setOnCancelListener { bannerKey = null }
            .show()
    }

    private companion object {
        const val STATE_TAB = "selected_tab"

        /** Returns true when the page's bridge scanner was asked to scan. */
        const val SCAN_LOOKUP_JS = """(function () {
  try {
    var n = window.MagpieNative;
    if (n && typeof n.scan === "function") { n.scan({ mode: "lookup", continuous: false }); return true; }
  } catch (e) {}
  return false;
})()"""
    }
}
