package ca.bunker41.magpie.main

import ca.bunker41.magpie.AppConfig
import dev.hotwire.core.turbo.visit.VisitProposal
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.routing.Router
import java.net.URI

/**
 * Signing in or out changes what every tab should show (as `SessionChange.swift` on iOS). Each
 * tab loads its page the first time it's selected, so a tab opened while signed out sits on the
 * sign-in page, and the page you signed in from would stay under Home, one Back away. When a
 * visit crosses the sign-in boundary, the app starts every tab again instead.
 *
 * Both directions start from pages that only exist on one side of it, so the fresh tabs (which
 * open at `/go/...`) can't trigger another restart.
 */
object SessionChange {
    /** Signing in, and choosing an organization to work in before there is one. */
    private val signInPaths = listOf(
        "/users/sign_in", "/users/two_factor", "/users/sign_up", "/users/password",
        "/users/confirmation", "/users/unlock", "/organizations/new",
    )

    /** Pages only someone signed in can see. */
    private val signedInPaths = listOf("/o/", "/account")

    fun restartsTabs(from: String?, to: String, baseUrl: String): Boolean {
        val fromUri = parse(from) ?: return false
        val toUri = parse(to) ?: return false
        val host = parse(baseUrl)?.host ?: return false
        if (!host.equals(fromUri.host, ignoreCase = true) || !host.equals(toUri.host, ignoreCase = true)) return false
        val fromPath = fromUri.path.orEmpty()
        val toPath = toUri.path.orEmpty()
        val signedIn = signInPaths.any { fromPath.startsWith(it) } && toPath.startsWith("/o/")
        val signedOut = signedInPaths.any { fromPath.startsWith(it) } && toPath == "/users/sign_in"
        return signedIn || signedOut
    }

    /** A visit that could cross the boundary, whatever page it comes from. */
    fun couldRestart(to: String, baseUrl: String): Boolean {
        val toUri = parse(to) ?: return false
        if (!toUri.host.equals(parse(baseUrl)?.host, ignoreCase = true)) return false
        val path = toUri.path.orEmpty()
        return path.startsWith("/o/") || path == "/users/sign_in"
    }

    /**
     * Whether the tab bar belongs on screen, from where a tab's first page landed after its
     * `/go/...` address redirected. In an organization it does. Signing in, or making a first
     * organization, it doesn't: every tab would land on that same page. Null for anything else
     * (the offline page, another site) leaves the bar as it is.
     */
    fun showsTabs(firstPage: String?, baseUrl: String): Boolean? {
        val uri = parse(firstPage) ?: return null
        if (!uri.host.equals(parse(baseUrl)?.host, ignoreCase = true)) return null
        val path = uri.path.orEmpty()
        return when {
            path.startsWith("/o/") -> true
            signInPaths.any { path.startsWith(it) } -> false
            else -> null
        }
    }

    private fun parse(url: String?): URI? =
        url?.let { runCatching { URI(it) }.getOrNull() }?.takeIf { !it.host.isNullOrEmpty() }
}

/** The activity that starts every tab again on Home, as at launch. */
interface TabRestarter {
    fun restartTabs()
}

/** The activity that hides the tab bar while signed out ([SessionChange.showsTabs]). */
interface TabBarHost {
    /** Where a tab's first page landed, after any redirect. */
    fun tabRootLoaded(url: String)
}

/**
 * Checked before Hotwire's own handlers: a visit that crosses the sign-in boundary is cancelled
 * and every tab starts again (iOS rejects the proposal the same way). Any other visit to one of
 * these app pages navigates, as Hotwire's app-navigation handler would decide for it.
 */
class SessionChangeRouteDecisionHandler : Router.RouteDecisionHandler {
    override val name = "session-change"

    override fun matches(proposal: VisitProposal, configuration: NavigatorConfiguration): Boolean =
        SessionChange.couldRestart(proposal.location, AppConfig.baseUrl)

    override fun handle(
        proposal: VisitProposal,
        configuration: NavigatorConfiguration,
        activity: HotwireActivity,
    ): Router.Decision {
        // The page the web view is on, after any redirect (a tab opened at /go/home and sent to sign in).
        val from = runCatching {
            activity.delegate.findNavigatorHost(configuration.navigatorHostId)?.navigator?.session?.webView?.url
        }.getOrNull()
        if (activity is TabRestarter && SessionChange.restartsTabs(from, proposal.location, AppConfig.baseUrl)) {
            // Not from inside this navigator's own routing: restarting resets it.
            activity.window.decorView.post { activity.restartTabs() }
            return Router.Decision.CANCEL
        }
        return Router.Decision.NAVIGATE
    }
}
