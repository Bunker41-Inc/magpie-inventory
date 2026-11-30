package com.example.magpie

import com.example.magpie.util.Urls

/** Build-time configuration (see app/build.gradle.kts for how BASE_URL is set). */
object AppConfig {
    /** Debug: http://10.0.2.2:3000 (emulator -> host). Release: https://magpieinventory.com. */
    val baseUrl: String = BuildConfig.BASE_URL.trimEnd('/')

    val appVersion: String = BuildConfig.VERSION_NAME

    /** Appended to the WebView user agent after Hotwire Native's own tokens. */
    val userAgentToken: String = "Magpie Android/${BuildConfig.VERSION_NAME}"

    val pathConfigurationUrl: String = Urls.join(baseUrl, "/configurations/android_v1.json")

    const val PATH_CONFIGURATION_ASSET = "json/android_v1.json"

    fun url(path: String): String = Urls.join(baseUrl, path)
}
