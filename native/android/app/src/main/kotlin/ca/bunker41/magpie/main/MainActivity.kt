package ca.bunker41.magpie.main

import android.content.Intent
import android.os.Bundle
import android.view.View
import androidx.activity.OnBackPressedCallback
import androidx.activity.enableEdgeToEdge
import androidx.core.content.edit
import androidx.core.view.isVisible
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import ca.bunker41.magpie.AppConfig
import ca.bunker41.magpie.BuildConfig
import ca.bunker41.magpie.MagpieApplication
import ca.bunker41.magpie.R
import ca.bunker41.magpie.offline.MutationOutcome
import ca.bunker41.magpie.offline.QueueSnapshot
import ca.bunker41.magpie.web.CameraPermission
import ca.bunker41.magpie.web.CameraPermissionHost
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

class MainActivity : HotwireActivity(), TabRestarter, TabBarHost, CameraPermissionHost {
    private lateinit var tabs: TabsController
    private lateinit var bottomNav: BottomNavigationView
    private var pendingDeepLink: String? = null
    private var deepLinkAttempts = 0
    private var banner: Snackbar? = null
    private var bannerKey: String? = null

    /** The pages' camera permission, asked here so the answer outlives the screen that asked. */
    override val cameraPermission = CameraPermission(this)

    /**
     * On every tab but Home: Back pops the tab's own pages first, as Hotwire's back callback does,
     * and returns to Home from the tab's first page. It's checked before Hotwire's callback, so it
     * must do both: going straight to Home would leave the tab's pages behind.
     */
    private val backToHome = object : OnBackPressedCallback(false) {
        override fun handleOnBackPressed() {
            val navigator = delegate.currentNavigator
            if (navigator?.host?.navController?.previousBackStackEntry != null) navigator.pop() else tabs.select(MagpieTab.HOME)
        }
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
        tabs.tabsShown = preferences.getBoolean(KEY_TABS_SHOWN, false)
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

    // ---- Signing in and out -------------------------------------------------------

    /**
     * Starts every tab again on Home, as at launch ([SessionChange]). Each started tab goes back
     * to its first page; the web views share the cookie store, so they open signed in (or out).
     */
    override fun restartTabs() {
        tabs.select(MagpieTab.HOME)
        delegate.resetNavigators()
    }

    // ---- The tab bar while signed out ------------------------------------------------

    /**
     * Signed out, every tab would open the sign-in page, so the tab bar is hidden until a tab's
     * first page lands in an organization ([SessionChange.showsTabs]). The answer is kept for the
     * next launch so the bar doesn't flash in or out; a new install starts signed out, so without
     * one it's hidden.
     */
    private val preferences by lazy { getSharedPreferences(PREFERENCES, MODE_PRIVATE) }

    override fun tabRootLoaded(url: String) {
        val shown = SessionChange.showsTabs(url, AppConfig.baseUrl) ?: return
        if (shown == tabs.tabsShown) return
        tabs.tabsShown = shown
        preferences.edit { putBoolean(KEY_TABS_SHOWN, shown) }
    }

    // ---- Scan tab -------------------------------------------------------------

    /**
     * Presses SCAN on the page's scanner head on screen (`window.MagpieScanHeadPull`, ADR-083):
     * the counter's, the Scan page's, a stock screen's, a count list's or a barcode box's. Their
     * camera runs in the web view ([ca.bunker41.magpie.web.MagpieWebChromeClient]); a page that
     * can't have it opens the full-screen scanner from the head, through the `barcode-scanner`
     * bridge. With no head on screen, the Scan page opens with its camera on (`/go/scan?open=1`).
     * The native side never decides what a code means.
     */
    private fun startLookupScan() {
        val navigator = tabs.navigatorFor(tabs.selected) ?: run {
            delegate.currentNavigator?.route(AppConfig.url(SCAN_PAGE))
            return
        }
        navigator.session.webView.evaluateJavascript(PULL_SCAN_HEAD_JS) { result ->
            if (result != "true") navigator.route(AppConfig.url(SCAN_PAGE))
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
            // Above the tab bar, unless it's hidden (signed out, when "Sign in" banners come).
            if (bottomNav.isVisible) anchorView = bottomNav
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
        const val PREFERENCES = "magpie_tabs"
        const val KEY_TABS_SHOWN = "tabs_shown"

        /** The Scan page, its camera opening at once, in the last organization used. */
        const val SCAN_PAGE = "/go/scan?open=1"

        /** Returns true when a scanner head on the page took the press. */
        const val PULL_SCAN_HEAD_JS = """(function () {
  try {
    if (typeof window.MagpieScanHeadPull === "function" && window.MagpieScanHeadPull()) return true;
  } catch (e) {}
  return false;
})()"""
    }
}
