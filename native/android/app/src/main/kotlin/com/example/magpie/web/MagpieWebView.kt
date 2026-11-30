package com.example.magpie.web

import android.content.Context
import com.example.magpie.AppConfig
import dev.hotwire.core.turbo.webview.HotwireWebView

/**
 * HotwireWebView sets "Hotwire Native Android; Turbo Native Android; bridge-components: [...];
 * <Chromium UA>" in its initializer. Hotwire only offers a *prefix* hook, so this subclass
 * appends the app token as a suffix: "... Magpie Android/<version>".
 * Rails detects native requests by the "Hotwire Native" token.
 */
class MagpieWebView(context: Context) : HotwireWebView(context, null) {
    init {
        val current = settings.userAgentString.orEmpty()
        if (!current.contains(AppConfig.userAgentToken)) {
            settings.userAgentString = "$current ${AppConfig.userAgentToken}".trim()
        }
    }
}
