package ca.bunker41.magpie.web

import android.annotation.SuppressLint
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import androidx.core.view.isVisible
import ca.bunker41.magpie.MagpieApplication
import ca.bunker41.magpie.R
import ca.bunker41.magpie.main.TabBarHost
import dev.hotwire.core.turbo.errors.HttpError
import dev.hotwire.core.turbo.errors.VisitError
import dev.hotwire.core.turbo.errors.WebError
import dev.hotwire.core.turbo.webview.HotwireWebChromeClient
import dev.hotwire.navigation.destinations.HotwireDestinationDeepLink
import dev.hotwire.navigation.fragments.HotwireWebFragment

/**
 * Default destination for every web screen: Hotwire's web fragment with native loading and
 * error screens (offline error with Retry), and the camera for the pages' scanner heads
 * (getUserMedia) once the app has the CAMERA permission, which the activity asks for
 * ([CameraPermission]): a screen can be replaced while Android's dialog is up. A tab's first
 * screen says where its page landed, for the tab bar ([TabBarHost]).
 */
@HotwireDestinationDeepLink(uri = "hotwire://fragment/web")
class MagpieWebFragment : HotwireWebFragment() {
    override fun createWebChromeClient(): HotwireWebChromeClient =
        MagpieWebChromeClient(navigator.session, (requireActivity() as CameraPermissionHost).cameraPermission)

    override fun onColdBootPageCompleted(location: String) {
        super.onColdBootPageCompleted(location)
        reportTabRoot()
    }

    override fun onVisitCompleted(location: String, completedOffline: Boolean) {
        super.onVisitCompleted(location, completedOffline)
        reportTabRoot()
    }

    /** A tab's first screen (not a modal): where its page landed, after any redirect (signed out, sign-in). */
    private fun reportTabRoot() {
        if (navigator.currentDestination !== this || !navigator.isAtStartDestination()) return
        val url = navigator.session.webView.url ?: return
        (activity as? TabBarHost)?.tabRootLoaded(url)
    }

    @SuppressLint("InflateParams")
    override fun createProgressView(location: String): View =
        layoutInflater.inflate(R.layout.view_progress, null)

    @SuppressLint("InflateParams")
    override fun createErrorView(error: VisitError): View {
        val view = layoutInflater.inflate(R.layout.view_error, null)
        val connected = context?.let { MagpieApplication.from(it).connectivity.isConnected() } ?: true
        val kind = classify(error, connected)

        view.findViewById<ImageView>(R.id.error_icon).setImageResource(
            if (kind == ErrorKind.OFFLINE) R.drawable.ic_cloud_off else R.drawable.ic_error_outline
        )
        view.findViewById<TextView>(R.id.error_title).setText(kind.title)
        view.findViewById<TextView>(R.id.error_body).setText(kind.body)
        view.findViewById<TextView>(R.id.error_details).apply {
            val description = error.description
            isVisible = kind != ErrorKind.OFFLINE && !description.isNullOrBlank()
            text = getString(R.string.error_details, description.orEmpty())
        }
        view.findViewById<View>(R.id.error_retry).setOnClickListener {
            refresh(displayProgress = true)
        }
        return view
    }

    enum class ErrorKind(val title: Int, val body: Int) {
        OFFLINE(R.string.error_offline_title, R.string.error_offline_body),
        SERVER(R.string.error_server_title, R.string.error_server_body),
        NOT_FOUND(R.string.error_not_found_title, R.string.error_not_found_body),
        GENERIC(R.string.error_generic_title, R.string.error_generic_body),
    }

    private fun classify(error: VisitError, connected: Boolean): ErrorKind = when {
        !connected -> ErrorKind.OFFLINE
        error is WebError.HostLookup || error is WebError.Connect || error is WebError.Timeout || error is WebError.IO -> ErrorKind.OFFLINE
        error is HttpError.ClientError.NotFound -> ErrorKind.NOT_FOUND
        error is HttpError.ServerError -> ErrorKind.SERVER
        else -> ErrorKind.GENERIC
    }
}
