package com.example.magpie.web

import com.example.magpie.util.Urls

/**
 * What to do when a page asks the WebView for the camera (getUserMedia), so the scanner head on
 * Magpie's own pages runs in the page as it does in a browser. Pure, so it's tested on the JVM.
 *
 * Only Magpie's own origin gets the camera, and only the camera: anything else asked for goes to
 * Hotwire's own handling. The runtime CAMERA permission comes first; when Android says the person
 * should be told why (they turned it down once), the reason is shown before asking again.
 */
object WebCamera {
    /** PermissionRequest.RESOURCE_VIDEO_CAPTURE. */
    const val VIDEO_CAPTURE = "android.webkit.resource.VIDEO_CAPTURE"

    enum class Answer { NOT_CAMERA, DENY, GRANT, ASK, EXPLAIN_THEN_ASK }

    fun answer(
        origin: String?,
        appUrl: String,
        resources: List<String>,
        cameraGranted: Boolean,
        explainFirst: Boolean,
    ): Answer {
        if (resources != listOf(VIDEO_CAPTURE)) return Answer.NOT_CAMERA
        val own = Urls.origin(appUrl)
        if (own == null || origin == null || Urls.origin(origin) != own) return Answer.DENY
        return when {
            cameraGranted -> Answer.GRANT
            explainFirst -> Answer.EXPLAIN_THEN_ASK
            else -> Answer.ASK
        }
    }
}
