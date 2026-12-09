package ca.bunker41.magpie.bridge

import android.util.Log
import ca.bunker41.magpie.MagpieApplication
import ca.bunker41.magpie.bridge.BridgeJson.element
import ca.bunker41.magpie.bridge.BridgeJson.string
import ca.bunker41.magpie.offline.DeviceCredentials
import ca.bunker41.magpie.offline.NewOperation
import ca.bunker41.magpie.util.Timestamps
import ca.bunker41.magpie.util.Urls
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/**
 * `offline-queue` bridge component (docs/NATIVE.md):
 *
 *   status     {}                                   -> { configured, organization, pending }
 *   device     {}                                   -> { device_id, device_name, platform: "android", app_version }
 *   configure  { token, api_base, organization, expires_at }
 *   enqueue    { id, type, payload, recorded_at }   -> { id, status: "stored" } after it is durably persisted
 *   clear      {}                                   (sign-out: queue, token and organization are deleted)
 *
 * Replies are always sent with the specific incoming message (not "last message for event"),
 * so rapid enqueues each get their own reply.
 */
class OfflineQueueComponent(
    name: String,
    private val delegate: BridgeDelegate<HotwireDestination>,
) : BridgeComponent<HotwireDestination>(name, delegate) {

    private val fragment get() = delegate.destination.fragment
    private val sync get() = MagpieApplication.from(fragment.requireContext()).offlineSync

    override fun onReceive(message: Message) {
        if (fragment.context == null) return
        val data = BridgeJson.objectOf(message.jsonData)
        when (message.event) {
            "status" -> {
                val status = sync.status()
                reply(message, buildJsonObject {
                    put("configured", status.configured)
                    if (status.organization != null) put("organization", status.organization) else put("organization", JsonNull)
                    put("pending", status.pending)
                }.toString())
            }

            "device" -> {
                val device = sync.device()
                reply(message, buildJsonObject {
                    put("device_id", device.deviceId)
                    put("device_name", device.deviceName)
                    put("platform", device.platform)
                    put("app_version", device.appVersion)
                }.toString())
            }

            "configure" -> {
                val token = data.string("token")
                val organization = data.string("organization")
                if (token.isNullOrBlank() || organization.isNullOrBlank()) {
                    Log.w(TAG, "configure ignored: token and organization are required")
                    return
                }
                val creds = DeviceCredentials(
                    token = token,
                    apiBase = data.string("api_base") ?: Urls.DEFAULT_API_BASE,
                    organization = organization,
                    expiresAt = data.string("expires_at"),
                )
                appScope.launch { sync.configure(creds) }
            }

            "enqueue" -> {
                val id = data.string("id")
                val type = data.string("type")
                if (id.isNullOrBlank() || type.isNullOrBlank()) {
                    reply(message, buildJsonObject {
                        if (id != null) put("id", id)
                        put("status", "error")
                        put("error", "invalid_operation")
                    }.toString())
                    return
                }
                val op = NewOperation(
                    id = id,
                    type = type,
                    payload = data.element("payload"),
                    recordedAt = data.string("recorded_at") ?: Timestamps.iso(System.currentTimeMillis()),
                )
                // A scope that outlives the page: the op must be persisted even if the person
                // navigates away immediately. Persistence itself runs on IO inside OfflineSync.
                appScope.launch {
                    val result = runCatching { sync.enqueue(op) }
                    result.exceptionOrNull()?.let { Log.e(TAG, "enqueue failed for $id", it) }
                    reply(message, buildJsonObject {
                        put("id", id)
                        if (result.isSuccess) put("status", "stored") else {
                            put("status", "error")
                            put("error", "storage_failed")
                        }
                    }.toString())
                }
            }

            "clear" -> appScope.launch { sync.clear() }

            else -> Log.w(TAG, "Unknown event '${message.event}'")
        }
    }

    private fun reply(message: Message, jsonData: String) {
        replyWith(message.replacing(jsonData = jsonData))
    }

    private companion object {
        const val TAG = "OfflineQueueComponent"
        /** Process-lifetime main-thread scope (replies must be sent on the main thread). */
        val appScope: CoroutineScope = MainScope()
    }
}
