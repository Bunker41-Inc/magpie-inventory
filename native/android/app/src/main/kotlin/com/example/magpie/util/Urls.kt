package com.example.magpie.util

import java.net.URI

/** Small, pure URL helpers (JVM-testable; no android.net.Uri). */
object Urls {
    const val DEFAULT_API_BASE = "/api/v1"

    /** Joins a base URL ("https://host[:port]") and an absolute path ("/go/home"). */
    fun join(baseUrl: String, path: String): String {
        val base = baseUrl.trimEnd('/')
        if (path.isEmpty()) return base
        return if (path.startsWith("/")) base + path else "$base/$path"
    }

    /** "scheme://host[:port]" of a URL, lower-cased, or null if it isn't an absolute http(s) URL. */
    fun origin(url: String): String? = try {
        val uri = URI(url)
        val scheme = uri.scheme?.lowercase()
        val host = uri.host?.lowercase()
        if ((scheme == "http" || scheme == "https") && !host.isNullOrEmpty()) {
            val port = if (uri.port == -1) "" else ":${uri.port}"
            "$scheme://$host$port"
        } else {
            null
        }
    } catch (_: Exception) {
        null
    }

    /**
     * Resolves the server-provided `api_base` (normally "/api/v1") plus an endpoint path
     * against the app's base URL. An absolute `api_base` is honoured only when it has the
     * same origin as [baseUrl], so the bearer token is never sent to another host.
     */
    fun apiUrl(baseUrl: String, apiBase: String?, endpoint: String): String {
        val raw = apiBase?.trim().orEmpty()
        val base = when {
            raw.isEmpty() -> join(baseUrl, DEFAULT_API_BASE)
            raw.startsWith("http://", ignoreCase = true) || raw.startsWith("https://", ignoreCase = true) ->
                if (origin(raw) != null && origin(raw) == origin(baseUrl)) raw.trimEnd('/') else join(baseUrl, DEFAULT_API_BASE)
            raw.startsWith("/") -> join(baseUrl, raw.trimEnd('/'))
            else -> join(baseUrl, "/" + raw.trimEnd('/'))
        }
        return join(base, endpoint)
    }
}
