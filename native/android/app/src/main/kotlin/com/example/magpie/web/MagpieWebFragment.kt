package com.example.magpie.web

import android.annotation.SuppressLint
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import androidx.core.view.isVisible
import com.example.magpie.MagpieApplication
import com.example.magpie.R
import dev.hotwire.core.turbo.errors.HttpError
import dev.hotwire.core.turbo.errors.VisitError
import dev.hotwire.core.turbo.errors.WebError
import dev.hotwire.navigation.destinations.HotwireDestinationDeepLink
import dev.hotwire.navigation.fragments.HotwireWebFragment

/**
 * Default destination for every web screen: Hotwire's web fragment with native loading and
 * error screens (offline error with Retry).
 */
@HotwireDestinationDeepLink(uri = "hotwire://fragment/web")
class MagpieWebFragment : HotwireWebFragment() {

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
