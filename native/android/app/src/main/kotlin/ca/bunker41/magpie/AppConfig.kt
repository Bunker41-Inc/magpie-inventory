package ca.bunker41.magpie

import ca.bunker41.magpie.util.Urls

/** Build-time configuration (see app/build.gradle.kts for how BASE_URL is set). */
object AppConfig {
    /** Debug: http://10.0.2.2:3000 (emulator -> host). Release: https://magpieinventory.com. */
    val baseUrl: String = BuildConfig.BASE_URL.trimEnd('/')

    val appVersion: String = BuildConfig.VERSION_NAME

    /** Appended to the WebView user agent after Hotwire Native's own tokens. */
    val userAgentToken: String = "Magpie Android/${BuildConfig.VERSION_NAME}"

    /**
     * Set in the web view for [baseUrl] at launch. The web view's service worker sends its requests
     * without [userAgentToken] or Hotwire Native's tokens; this cookie, which they carry, tells Rails
     * they're the app's all the same (`NativeAppRecognition`).
     */
    const val NATIVE_APP_COOKIE = "native_app=1; Path=/; Max-Age=31536000; SameSite=Lax"

    val pathConfigurationUrl: String = Urls.join(baseUrl, "/configurations/android_v1.json")

    const val PATH_CONFIGURATION_ASSET = "json/android_v1.json"

    fun url(path: String): String = Urls.join(baseUrl, path)
}
