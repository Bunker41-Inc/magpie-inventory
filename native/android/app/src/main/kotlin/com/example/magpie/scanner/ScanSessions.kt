package com.example.magpie.scanner

import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * Connects a bridge `scan` request to the [ScannerActivity] it opened. The activity reports
 * each accepted code and exactly one terminal event; the bridge component turns those into
 * replies. A process-wide registry (rather than an activity result) lets continuous mode reply
 * many times while the scanner stays open, and survives scanner recreation on rotation.
 * All callbacks are invoked on the main thread.
 */
object ScanSessions {
    data class ScanResult(val code: String, val symbology: String)

    sealed interface End {
        /** The person closed the scanner -> `{ cancelled: true }`. */
        data object Cancelled : End

        /** Single-shot scan delivered its code; no further reply. */
        data object Completed : End

        /** `{ error: "camera_denied" | "unavailable" }`. */
        data class Failed(val reason: String) : End
    }

    interface Listener {
        fun onCode(result: ScanResult)
        fun onEnd(end: End)
    }

    const val ERROR_CAMERA_DENIED = "camera_denied"
    const val ERROR_UNAVAILABLE = "unavailable"

    private val sessions = ConcurrentHashMap<String, Listener>()

    fun open(listener: Listener): String = UUID.randomUUID().toString().also { sessions[it] = listener }

    fun isOpen(id: String): Boolean = sessions.containsKey(id)

    fun deliver(id: String, result: ScanResult): Boolean {
        val listener = sessions[id] ?: return false
        listener.onCode(result)
        return true
    }

    fun end(id: String, end: End) {
        sessions.remove(id)?.onEnd(end)
    }
}
