package com.example.magpie.main

import androidx.annotation.IdRes
import com.example.magpie.AppConfig
import com.example.magpie.R
import dev.hotwire.navigation.navigator.NavigatorConfiguration

/**
 * Bottom navigation tabs (docs/NATIVE.md §3). Web tabs each own a Hotwire navigator whose
 * start location is a `/go/<destination>` entry point (Rails redirects into the last-used
 * organization, or to sign-in). Scan is a native action, not a navigator.
 */
enum class MagpieTab(
    @IdRes val menuItemId: Int,
    val path: String?,
    @IdRes val navigatorHostId: Int?,
) {
    HOME(R.id.tab_home, "/go/home", R.id.home_navigator_host),
    ITEMS(R.id.tab_items, "/go/items", R.id.items_navigator_host),
    SCAN(R.id.tab_scan, null, null),
    COUNTS(R.id.tab_counts, "/go/counts", R.id.counts_navigator_host),
    MORE(R.id.tab_more, "/go/more", R.id.more_navigator_host);

    val configuration: NavigatorConfiguration? by lazy {
        if (path == null || navigatorHostId == null) null
        else NavigatorConfiguration(name = name.lowercase(), startLocation = AppConfig.url(path), navigatorHostId = navigatorHostId)
    }

    companion object {
        val webTabs: List<MagpieTab> = entries.filter { it.configuration != null }

        /** Every navigator the activity can host (required by HotwireActivity). */
        val navigatorConfigurations: List<NavigatorConfiguration> = webTabs.mapNotNull { it.configuration }

        fun forMenuItem(@IdRes id: Int): MagpieTab? = entries.firstOrNull { it.menuItemId == id }

        fun forHost(@IdRes hostId: Int): MagpieTab? = entries.firstOrNull { it.navigatorHostId == hostId }
    }
}
