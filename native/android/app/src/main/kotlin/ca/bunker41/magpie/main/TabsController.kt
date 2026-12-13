package ca.bunker41.magpie.main

import android.os.Build
import android.os.Bundle
import android.view.View
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.isVisible
import androidx.navigation.NavController
import androidx.navigation.NavDestination
import com.google.android.material.bottomnavigation.BottomNavigationView
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.Navigator
import dev.hotwire.navigation.navigator.NavigatorHost
import java.util.Collections
import java.util.WeakHashMap

/**
 * Bottom navigation for Hotwire navigators plus one native action tab (Scan).
 *
 * Hotwire's HotwireBottomNavigationController maps every menu item to a navigator, so it can't
 * host an action item; this controller follows the same approach (one NavigatorHost per web
 * tab, `setCurrentNavigator` on switch, hide the bar in modals and while the keyboard is up,
 * reselect = pop to the tab root) and adds:
 *  - Scan runs [onScan] without changing the selected tab;
 *  - NavigatorHosts are added lazily the first time their tab is shown, so launch only loads
 *    the visible tab (FragmentManager restores the hosts that existed after process death).
 */
class TabsController(
    private val activity: HotwireActivity,
    private val bottomNav: BottomNavigationView,
    private val onScan: () -> Unit,
    private val onTabChanged: (MagpieTab) -> Unit,
) : NavController.OnDestinationChangedListener {

    var selected: MagpieTab = MagpieTab.HOME
        private set

    /** Off while signed out ([SessionChange.showsTabs]): every tab would open the sign-in page. */
    var tabsShown = true
        set(value) {
            field = value
            updateVisibility()
        }

    private var keyboardVisible = false
    private var destinationIsModal = false
    private val observedControllers = Collections.newSetFromMap(WeakHashMap<NavController, Boolean>())

    fun start(initial: MagpieTab) {
        bottomNav.setOnItemSelectedListener { item ->
            when (val tab = MagpieTab.forMenuItem(item.itemId)) {
                null -> false
                MagpieTab.SCAN -> {
                    onScan()
                    false // keep the current tab selected
                }
                else -> {
                    show(tab)
                    true
                }
            }
        }
        bottomNav.setOnItemReselectedListener { item ->
            when (val tab = MagpieTab.forMenuItem(item.itemId)) {
                null, MagpieTab.SCAN -> Unit
                else -> navigatorFor(tab)?.clearAll()
            }
        }
        applyWindowInsets()
        select(if (initial == MagpieTab.SCAN) MagpieTab.HOME else initial)
    }

    /** Selects a web tab programmatically (menu state + navigator). */
    fun select(tab: MagpieTab) {
        if (tab.configuration == null) return
        bottomNav.menu.findItem(tab.menuItemId)?.isChecked = true
        show(tab)
    }

    fun navigatorFor(tab: MagpieTab): Navigator? {
        val hostId = tab.navigatorHostId ?: return null
        val host = activity.supportFragmentManager.findFragmentById(hostId) as? NavigatorHost ?: return null
        return if (host.isReady()) host.navigator else null
    }

    /** Called from HotwireActivity.onNavigatorReady to track modal destinations per host. */
    fun onNavigatorReady(navigator: Navigator) {
        val controller = navigator.host.navController
        if (observedControllers.add(controller)) controller.addOnDestinationChangedListener(this)
    }

    override fun onDestinationChanged(controller: NavController, destination: NavDestination, arguments: Bundle?) {
        if (activity.delegate.currentNavigator?.host?.navController == controller) {
            // Same check as Hotwire's HotwireBottomNavigationController ("presentation-context" argument).
            destinationIsModal = arguments?.getString(ARG_PRESENTATION_CONTEXT).equals("modal", ignoreCase = true)
            updateVisibility()
        }
    }

    private fun show(tab: MagpieTab) {
        val configuration = tab.configuration ?: return
        selected = tab
        activity.delegate.setCurrentNavigator(configuration)
        ensureHost(tab)
        MagpieTab.webTabs.forEach { webTab ->
            webTab.navigatorHostId?.let { activity.findViewById<View>(it)?.isVisible = webTab == tab }
        }
        destinationIsModal = activity.delegate.currentNavigator?.currentDestination?.isModal == true
        updateVisibility()
        onTabChanged(tab)
    }

    private fun ensureHost(tab: MagpieTab) {
        val hostId = tab.navigatorHostId ?: return
        val fragmentManager = activity.supportFragmentManager
        if (fragmentManager.findFragmentById(hostId) == null && !fragmentManager.isStateSaved) {
            fragmentManager.beginTransaction()
                .setReorderingAllowed(true)
                .add(hostId, NavigatorHost())
                .commitNow()
        }
    }

    private fun applyWindowInsets() {
        ViewCompat.setOnApplyWindowInsetsListener(bottomNav) { view, insets ->
            insets.getInsets(WindowInsetsCompat.Type.systemBars()).apply {
                view.setPadding(left, 0, right, bottom)
            }
            keyboardVisible = insets.isVisible(WindowInsetsCompat.Type.ime())
            updateVisibility()
            insets
        }
    }

    private fun updateVisibility() {
        bottomNav.isVisible = tabsShown && !keyboardVisible && !destinationIsModal
        // The tab bar runs down behind the system's navigation buttons, so they sit on it, as Android's edge-to-edge
        // guidance and the web's tab bar do. With 3-button navigation Android otherwise lays a translucent white scrim
        // behind them, a second, whiter band under the bar. While the bar is hidden (signed out, the keyboard up, a
        // modal) the page is behind the buttons instead, so the scrim comes back for them.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            activity.window.isNavigationBarContrastEnforced = !bottomNav.isVisible
        }
    }

    private companion object {
        const val ARG_PRESENTATION_CONTEXT = "presentation-context"
    }
}
