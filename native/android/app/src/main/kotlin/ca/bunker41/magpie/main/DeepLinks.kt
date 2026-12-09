package ca.bunker41.magpie.main

import ca.bunker41.magpie.util.Urls
import java.net.URI

/**
 * Maps incoming links to a URL on the configured server (pure; unit-tested).
 *
 *   https://<appLinkHost>/s/<code>       -> <base>/s/<code>       (label QR codes, App Links)
 *   https://<appLinkHost>/o/<org>/...    -> <base>/o/<org>/...
 *   magpie://s/<code>                    -> <base>/s/<code>       (development)
 *   magpie://o/<org>/items/42            -> <base>/o/<org>/items/42
 *   magpie:///go/counts                  -> <base>/go/counts
 *
 * The path is always re-rooted on BuildConfig.BASE_URL, so a production label scanned with a
 * debug build opens the local server, and the URL is always an origin Hotwire trusts.
 */
object DeepLinks {
    const val SCHEME = "magpie"
    private val ALLOWED_PREFIXES = listOf("/s/", "/o/", "/go/")

    fun resolve(link: String, baseUrl: String, appLinkHost: String): String? {
        val uri = try {
            URI(link)
        } catch (_: Exception) {
            return null
        }
        val path = when (uri.scheme?.lowercase()) {
            "https", "http" -> {
                val host = uri.host?.lowercase() ?: return null
                val baseHost = Urls.origin(baseUrl)?.let { URI(it).host?.lowercase() }
                if (host != appLinkHost.lowercase() && host != baseHost) return null
                uri.rawPath
            }
            SCHEME -> {
                // magpie://s/CODE parses "s" as the authority; magpie:///s/CODE has an empty one.
                val authority = uri.rawAuthority.orEmpty()
                if (authority.isEmpty()) uri.rawPath else "/" + authority + uri.rawPath.orEmpty()
            }
            else -> return null
        } ?: return null

        // `path` is already percent-encoded (raw); normalizing removes "." / ".." segments so a
        // link can't escape the allowed prefixes (e.g. /s/../users/edit).
        val normalized = try {
            URI("http://placeholder$path").normalize().rawPath
        } catch (_: Exception) {
            null
        } ?: return null

        if (ALLOWED_PREFIXES.none { normalized.startsWith(it) && normalized.length > it.length }) return null

        val query = uri.rawQuery?.let { "?$it" }.orEmpty()
        val fragment = uri.rawFragment?.let { "#$it" }.orEmpty()
        return Urls.join(baseUrl, normalized) + query + fragment
    }
}
