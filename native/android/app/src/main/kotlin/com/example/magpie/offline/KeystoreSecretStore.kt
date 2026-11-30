package com.example.magpie.offline

import android.annotation.SuppressLint
import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import androidx.core.content.edit
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Encrypted key/value storage backed by the Android Keystore.
 *
 * Why not `EncryptedSharedPreferences`? Every API in `androidx.security:security-crypto` is
 * deprecated as of 1.1.0, so this uses the maintained platform primitives directly: a
 * non-exportable AES-256-GCM key generated inside the Android Keystore (hardware-backed where
 * available) encrypts each value; only ciphertext + IV are written to a private
 * SharedPreferences file, which is excluded from backups and device transfer.
 *
 * Each value is bound to its key name as GCM associated data, so ciphertexts can't be swapped
 * between entries. If decryption fails (e.g. the Keystore key was lost after a restore), the
 * entry is dropped and treated as missing; for the token that simply makes the web view
 * register the device again.
 *
 * Writes use commit() (synchronous) on purpose: a token or device id must be on disk before it
 * is relied on. Callers run off the main thread.
 */
@SuppressLint("ApplySharedPref")
class KeystoreSecretStore(
    context: Context,
    prefsName: String = "magpie_secure",
    private val keyAlias: String = "magpie.secret-store.v1",
) : SecretStore {
    private val prefs: SharedPreferences = context.applicationContext.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
    private val lock = Any()

    override fun get(key: String): String? = synchronized(lock) {
        val stored = prefs.getString(key, null) ?: return null
        try {
            val (iv, ciphertext) = stored.split(':', limit = 2).let { Base64.decode(it[0], B64) to Base64.decode(it[1], B64) }
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(TAG_BITS, iv))
            cipher.updateAAD(key.toByteArray(Charsets.UTF_8))
            String(cipher.doFinal(ciphertext), Charsets.UTF_8)
        } catch (e: Exception) {
            Log.w(TAG, "Dropping unreadable secret '$key': ${e.javaClass.simpleName}")
            prefs.edit(commit = true) { remove(key) }
            null
        }
    }

    override fun put(key: String, value: String): Unit = synchronized(lock) {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        cipher.updateAAD(key.toByteArray(Charsets.UTF_8))
        val ciphertext = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val encoded = Base64.encodeToString(cipher.iv, B64) + ":" + Base64.encodeToString(ciphertext, B64)
        prefs.edit(commit = true) { putString(key, encoded) }
    }

    override fun remove(vararg keys: String): Unit = synchronized(lock) {
        prefs.edit(commit = true) { keys.forEach { remove(it) } }
    }

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        (keyStore.getKey(keyAlias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(keyAlias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }

    private companion object {
        const val TAG = "MagpieSecrets"
        const val ANDROID_KEYSTORE = "AndroidKeyStore"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val TAG_BITS = 128
        const val B64 = Base64.NO_WRAP
    }
}
