package ca.bunker41.magpie.main

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same cases as iOS's SessionChangeTests. */
class SessionChangeTest {
    private val base = "http://10.0.2.2:3000"

    private fun restarts(from: String?, to: String) = SessionChange.restartsTabs(from?.let { base + it }, base + to, base)

    @Test
    fun `signing in restarts the tabs`() {
        assertTrue(restarts("/users/sign_in", "/o/demo-hardware-co/"))
        assertTrue(restarts("/users/two_factor", "/o/demo-hardware-co/items"))
        assertTrue("the first organization, after signing up", restarts("/organizations/new", "/o/new-co/"))
    }

    @Test
    fun `signing out restarts the tabs`() {
        assertTrue(restarts("/o/demo-hardware-co/settings", "/users/sign_in"))
        assertTrue(restarts("/account/security", "/users/sign_in"))
    }

    @Test
    fun `ordinary visits do not`() {
        assertFalse(restarts("/o/demo-hardware-co/", "/o/demo-hardware-co/items"))
        assertFalse("still signing in", restarts("/users/sign_in", "/users/two_factor"))
        assertFalse("reading a page while signed out", restarts("/users/sign_in", "/help/privacy"))
        assertFalse(restarts("/users/sign_in", "/users/password/new"))
    }

    @Test
    fun `fresh tabs can't restart again`() {
        // A restarted tab opens at /go/... and, signed out, is redirected to sign in.
        assertFalse(restarts(null, "/go/home"))
        assertFalse(restarts("/go/home", "/users/sign_in"))
        assertFalse(restarts("/users/sign_in", "/users/sign_in"))
    }

    @Test
    fun `other hosts are ignored`() {
        assertFalse(SessionChange.restartsTabs("$base/users/sign_in", "https://example.com/o/x", base))
        assertFalse(SessionChange.restartsTabs("https://example.com/users/sign_in", "$base/o/x", base))
    }

    @Test
    fun `only visits to a signed-in page or the sign-in page could restart`() {
        assertTrue(SessionChange.couldRestart("$base/o/demo-hardware-co/items", base))
        assertTrue(SessionChange.couldRestart("$base/users/sign_in", base))
        assertFalse(SessionChange.couldRestart("$base/users/sign_in/extra", base))
        assertFalse(SessionChange.couldRestart("$base/go/home", base))
        assertFalse(SessionChange.couldRestart("https://example.com/o/x", base))
        assertFalse(SessionChange.couldRestart("not a url", base))
    }

    // The tab bar: hidden while every tab would open the sign-in page.

    private fun showsTabs(path: String) = SessionChange.showsTabs(base + path, base)

    @Test
    fun `the tabs show once a tab lands in an organization`() {
        assertEquals(true, showsTabs("/o/demo-hardware-co/"))
        assertEquals(true, showsTabs("/o/demo-hardware-co/items"))
    }

    @Test
    fun `the tabs hide while signing in`() {
        assertEquals("signed out, every tab lands here", false, showsTabs("/users/sign_in"))
        assertEquals(false, showsTabs("/users/two_factor"))
        assertEquals(false, showsTabs("/users/sign_up"))
        assertEquals(false, showsTabs("/users/password/new"))
        assertEquals("signed in without an organization yet, every tab lands here", false, showsTabs("/organizations/new"))
    }

    @Test
    fun `other pages leave the tabs as they are`() {
        assertNull("offline, a tab can land on the offline page whether signed in or not", showsTabs("/offline"))
        assertNull(showsTabs("/go/home"))
        assertNull(SessionChange.showsTabs("https://example.com/users/sign_in", base))
        assertNull(SessionChange.showsTabs(null, base))
    }
}
