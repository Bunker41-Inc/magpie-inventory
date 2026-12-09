package ca.bunker41.magpie.web

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.core.content.ContextCompat
import ca.bunker41.magpie.R
import com.google.android.material.dialog.MaterialAlertDialogBuilder

/** The activity that asks for the pages' camera ([CameraPermission]). */
interface CameraPermissionHost {
    val cameraPermission: CameraAsker
}

/**
 * The CAMERA permission for the pages' scanner heads (getUserMedia, [MagpieWebChromeClient]),
 * asked by the activity so the answer outlives the screen that asked. A visit that replaces the
 * screen, like the redirect from /go/scan to the Scan page, destroys its fragment while Android's
 * dialog is up; the page stays on screen in the same web view and is still waiting. Every request
 * waiting when the answer comes gets it, and one that comes while the dialog is up joins it
 * instead of asking again.
 */
class CameraPermission(private val activity: ComponentActivity) : CameraAsker {
    private val waiters = CameraWaiters()
    private var reason: AlertDialog? = null

    // Registered while the activity is being created, as registerForActivityResult requires.
    private val launcher = activity.registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        answerAll(granted)
    }

    override fun cameraGranted(): Boolean =
        ContextCompat.checkSelfPermission(activity, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    override fun shouldExplainCamera(): Boolean = activity.shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)

    override fun askForCamera(explainFirst: Boolean, answer: (Boolean) -> Unit) {
        if (!waiters.add(answer)) return
        if (!explainFirst) return launcher.launch(Manifest.permission.CAMERA)
        // The same reason the full-screen scanner gives (ScannerActivity).
        reason = MaterialAlertDialogBuilder(activity)
            .setTitle(R.string.scanner_permission_title)
            .setMessage(R.string.scanner_permission_rationale)
            .setPositiveButton(R.string.scanner_permission_continue) { _, _ ->
                reason = null
                launcher.launch(Manifest.permission.CAMERA)
            }
            .setNegativeButton(R.string.scanner_permission_not_now) { _, _ -> answerAll(false) }
            .setOnCancelListener { answerAll(false) }
            .show()
    }

    private fun answerAll(granted: Boolean) {
        reason?.dismiss()
        reason = null
        waiters.answer(granted)
    }
}

/** Who is waiting for the answer to one camera permission request. */
class CameraWaiters {
    private val waiting = mutableListOf<(Boolean) -> Unit>()

    /** Adds [answer]; true when nothing was being asked yet, so the caller asks now. */
    fun add(answer: (Boolean) -> Unit): Boolean {
        waiting += answer
        return waiting.size == 1
    }

    /** Answers everyone waiting, once each. */
    fun answer(granted: Boolean) {
        val all = waiting.toList()
        waiting.clear()
        all.forEach { it(granted) }
    }
}
