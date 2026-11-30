package com.example.magpie.offline

import com.example.magpie.util.Timestamps
import com.example.magpie.util.Urls
import java.util.UUID

/** Key/value storage for secrets. Android implementation: [KeystoreSecretStore]. */
interface SecretStore {
    fun get(key: String): String?
    fun put(key: String, value: String)
    fun remove(vararg keys: String)
}

/** The device token issued by `POST /o/<org>/native/device_token`, as passed to `configure`. */
data class DeviceCredentials(
    val token: String,
    val apiBase: String,
    val organization: String,
    val expiresAt: String?,
) {
    /** True when the token has expired or expires within [marginMs]; unknown expiry counts as valid. */
    fun isExpiring(nowMs: Long, marginMs: Long): Boolean {
        val expires = Timestamps.parseMs(expiresAt) ?: return false
        return expires - nowMs <= marginMs
    }
}

/**
 * Device id + device token, kept in encrypted storage. The device id is a random UUID created
 * once and kept across sign-outs (it identifies the install, not the person).
 */
class CredentialStore(
    private val secrets: SecretStore,
    private val newId: () -> String = { UUID.randomUUID().toString() },
) {
    private val lock = Any()

    fun deviceId(): String = synchronized(lock) {
        secrets.get(KEY_DEVICE_ID) ?: newId().also { secrets.put(KEY_DEVICE_ID, it) }
    }

    fun current(): DeviceCredentials? = synchronized(lock) {
        val token = secrets.get(KEY_TOKEN)?.takeIf { it.isNotBlank() } ?: return null
        val organization = secrets.get(KEY_ORGANIZATION)?.takeIf { it.isNotBlank() } ?: return null
        DeviceCredentials(
            token = token,
            apiBase = secrets.get(KEY_API_BASE)?.takeIf { it.isNotBlank() } ?: Urls.DEFAULT_API_BASE,
            organization = organization,
            expiresAt = secrets.get(KEY_EXPIRES_AT),
        )
    }

    fun save(credentials: DeviceCredentials) = synchronized(lock) {
        secrets.put(KEY_TOKEN, credentials.token)
        secrets.put(KEY_API_BASE, credentials.apiBase)
        secrets.put(KEY_ORGANIZATION, credentials.organization)
        if (credentials.expiresAt.isNullOrBlank()) secrets.remove(KEY_EXPIRES_AT) else secrets.put(KEY_EXPIRES_AT, credentials.expiresAt)
    }

    /** Sign-out: forget token and organization (keeps the device id). */
    fun clear() = synchronized(lock) {
        secrets.remove(KEY_TOKEN, KEY_API_BASE, KEY_ORGANIZATION, KEY_EXPIRES_AT)
    }

    companion object {
        const val KEY_DEVICE_ID = "device_id"
        const val KEY_TOKEN = "token"
        const val KEY_API_BASE = "api_base"
        const val KEY_ORGANIZATION = "organization"
        const val KEY_EXPIRES_AT = "expires_at"
    }
}
