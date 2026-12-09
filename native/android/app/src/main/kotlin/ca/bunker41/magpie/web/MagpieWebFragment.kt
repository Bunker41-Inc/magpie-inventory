package ca.bunker41.magpie.web

import android.Manifest
import android.annotation.SuppressLint
import android.content.pm.PackageManager
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.core.content.ContextCompat
import androidx.core.view.isVisible
import ca.bunker41.magpie.MagpieApplication
import ca.bunker41.magpie.R
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import dev.hotwire.core.turbo.errors.HttpError
import dev.hotwire.core.turbo.errors.VisitError
import dev.hotwire.core.turbo.errors.WebError
import dev.hotwire.core.turbo.webview.HotwireWebChromeClient
import dev.hotwire.navigation.destinations.HotwireDestinationDeepLink
import dev.hotwire.navigation.fragments.HotwireWebFragment

/**
 * Default destination for every web screen: Hotwire's web fragment with native loading and
 * error screens (offline error with Retry), and the camera for the pages' scanner heads
 * (getUserMedia) once the app has the CAMERA permission.
 */
@HotwireDestinationDeepLink(uri = "hotwire://fragment/web")
class MagpieWebFragment : HotwireWebFragment(), CameraAsker {
    private var cameraAnswer: ((Boolean) -> Unit)? = null
    private var reason: AlertDialog? = null

    private val cameraPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        answerCamera(granted)
    }

    override fun createWebChromeClient(): HotwireWebChromeClient = MagpieWebChromeClient(navigator.session, this)

    override fun cameraGranted(): Boolean =
        context?.let { ContextCompat.checkSelfPermission(it, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED } ?: false

    override fun shouldExplainCamera(): Boolean = shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)

    override fun askForCamera(explainFirst: Boolean, answer: (Boolean) -> Unit) {
        answerCamera(false)
        if (!isAdded) return answer(false)
        cameraAnswer = answer
        if (!explainFirst) return cameraPermission.launch(Manifest.permission.CAMERA)
        // The same reason the full-screen scanner gives (ScannerActivity).
        reason = MaterialAlertDialogBuilder(requireContext())
            .setTitle(R.string.scanner_permission_title)
            .setMessage(R.string.scanner_permission_rationale)
            .setPositiveButton(R.string.scanner_permission_continue) { _, _ ->
                reason = null
                cameraPermission.launch(Manifest.permission.CAMERA)
            }
            .setNegativeButton(R.string.scanner_permission_not_now) { _, _ -> answerCamera(false) }
            .setOnCancelListener { answerCamera(false) }
            .show()
    }

    override fun stopAskingForCamera() {
        reason?.dismiss()
        reason = null
        cameraAnswer = null
    }

    override fun onDestroyView() {
        answerCamera(false)
        super.onDestroyView()
    }

    private fun answerCamera(granted: Boolean) {
        reason?.dismiss()
        reason = null
        cameraAnswer?.also { cameraAnswer = null }?.invoke(granted)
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
