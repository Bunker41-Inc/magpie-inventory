package com.example.magpie.bridge

import android.content.pm.PackageManager
import android.util.Log
import com.example.magpie.bridge.BridgeJson.boolean
import com.example.magpie.bridge.BridgeJson.string
import com.example.magpie.scanner.ScanSessions
import com.example.magpie.scanner.ScannerActivity
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/**
 * `barcode-scanner` bridge component (docs/NATIVE.md).
 *
 *   web -> native  "scan"  { mode, continuous, title }
 *   native -> web  reply   { code, symbology }      once per accepted code (repeatable when continuous)
 *                  reply   { cancelled: true }      the person closed the scanner
 *                  reply   { error: "camera_denied" | "unavailable" }
 *
 * The web side decides what a code means for the given mode; this component only scans.
 */
class BarcodeScannerComponent(
    name: String,
    private val delegate: BridgeDelegate<HotwireDestination>,
) : BridgeComponent<HotwireDestination>(name, delegate) {

    private var openSessionId: String? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "scan" -> startScan(message)
            else -> Log.w(TAG, "Unknown event '${message.event}'")
        }
    }

    override fun onStop() {
        // The scanner activity stops this destination; keep the session so replies still arrive.
    }

    private fun startScan(message: Message) {
        val data = BridgeJson.objectOf(message.jsonData)
        val mode = data.string("mode") ?: "lookup"
        val continuous = data.boolean("continuous") ?: false
        val title = data.string("title")

        val fragment = delegate.destination.fragment
        val context = fragment.context
        if (context == null || !context.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)) {
            reply(message, error = ScanSessions.ERROR_UNAVAILABLE)
            return
        }

        // Only one scanner at a time: a new request closes any previous session.
        openSessionId?.let { ScanSessions.end(it, ScanSessions.End.Cancelled) }

        val sessionId = ScanSessions.open(object : ScanSessions.Listener {
            override fun onCode(result: ScanSessions.ScanResult) {
                replyWith(message.replacing(jsonData = buildJsonObject {
                    put("code", result.code)
                    put("symbology", result.symbology)
                }.toString()))
            }

            override fun onEnd(end: ScanSessions.End) {
                openSessionId = null
                when (end) {
                    ScanSessions.End.Cancelled -> replyWith(message.replacing(jsonData = buildJsonObject { put("cancelled", true) }.toString()))
                    is ScanSessions.End.Failed -> reply(message, error = end.reason)
                    ScanSessions.End.Completed -> Unit
                }
            }
        })
        openSessionId = sessionId
        fragment.startActivity(ScannerActivity.intent(context, sessionId, mode, continuous, title))
    }

    private fun reply(message: Message, error: String) {
        replyWith(message.replacing(jsonData = buildJsonObject { put("error", error) }.toString()))
    }

    private companion object {
        const val TAG = "BarcodeScannerComponent"
    }
}
