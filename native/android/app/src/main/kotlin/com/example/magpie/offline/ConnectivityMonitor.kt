package com.example.magpie.offline

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities

/**
 * Calls [onConnectivityRegained] when the default network becomes usable (validated internet)
 * after having been unavailable. Registered once for the process lifetime.
 */
class ConnectivityMonitor(
    context: Context,
    private val onConnectivityRegained: () -> Unit,
) {
    private val connectivityManager = context.applicationContext.getSystemService(ConnectivityManager::class.java)

    @Volatile
    private var validated = false

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) {
            val nowValidated = capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
            val regained = nowValidated && !validated
            validated = nowValidated
            if (regained) onConnectivityRegained()
        }

        override fun onLost(network: Network) {
            validated = false
        }
    }

    fun start() {
        try {
            connectivityManager?.registerDefaultNetworkCallback(callback)
        } catch (_: RuntimeException) {
            // Too many callbacks registered or a platform quirk: foreground/WorkManager triggers still work.
        }
    }

    /** True when the active network claims internet access (not necessarily validated). */
    fun isConnected(): Boolean {
        val cm = connectivityManager ?: return true
        val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
        return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }
}
