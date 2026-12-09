package com.example.magpie.web

import android.webkit.PermissionRequest
import com.example.magpie.AppConfig
import dev.hotwire.core.turbo.session.Session
import dev.hotwire.core.turbo.webview.HotwireWebChromeClient

/** Asks for the runtime CAMERA permission (with the reason first when Android says to) and answers. */
interface CameraAsker {
    fun cameraGranted(): Boolean
    fun shouldExplainCamera(): Boolean
    fun askForCamera(explainFirst: Boolean, answer: (Boolean) -> Unit)
    fun stopAskingForCamera()
}

/**
 * Hotwire's chrome client, with the page's camera requests answered by Magpie (see [WebCamera]):
 * the scanner heads use the camera in the page, and the full-screen scanner is only the fallback.
 */
class MagpieWebChromeClient(session: Session, private val camera: CameraAsker) : HotwireWebChromeClient(session) {
    private var waiting: PermissionRequest? = null

    override fun onPermissionRequest(request: PermissionRequest) {
        val answer = WebCamera.answer(
            origin = request.origin?.toString(),
            appUrl = AppConfig.baseUrl,
            resources = request.resources.orEmpty().toList(),
            cameraGranted = camera.cameraGranted(),
            explainFirst = camera.shouldExplainCamera(),
        )
        when (answer) {
            WebCamera.Answer.NOT_CAMERA -> super.onPermissionRequest(request)
            WebCamera.Answer.DENY -> request.deny()
            WebCamera.Answer.GRANT -> request.grant(arrayOf(WebCamera.VIDEO_CAPTURE))
            WebCamera.Answer.ASK, WebCamera.Answer.EXPLAIN_THEN_ASK -> {
                waiting?.deny()
                waiting = request
                camera.askForCamera(explainFirst = answer == WebCamera.Answer.EXPLAIN_THEN_ASK) { granted ->
                    if (waiting !== request) return@askForCamera
                    waiting = null
                    if (granted) request.grant(arrayOf(WebCamera.VIDEO_CAPTURE)) else request.deny()
                }
            }
        }
    }

    override fun onPermissionRequestCanceled(request: PermissionRequest) {
        if (waiting === request) {
            waiting = null
            camera.stopAskingForCamera()
        } else {
            super.onPermissionRequestCanceled(request)
        }
    }
}
