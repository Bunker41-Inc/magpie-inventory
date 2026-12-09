package ca.bunker41.magpie.main

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DeepLinksTest {
    private val base = "http://10.0.2.2:3000"
    private val host = "app.example.com"

    private fun resolve(link: String) = DeepLinks.resolve(link, base, host)

    @Test
    fun `app links for label codes and organization paths are re-rooted on the base url`() {
        assertEquals("$base/s/ABC123", resolve("https://app.example.com/s/ABC123"))
        assertEquals("$base/o/acme/items/42?tab=stock#levels", resolve("https://APP.example.com/o/acme/items/42?tab=stock#levels"))
    }

    @Test
    fun `links on the base url host are accepted too`() {
        assertEquals("$base/s/X", resolve("http://10.0.2.2:3000/s/X"))
    }

    @Test
    fun `development scheme variants`() {
        assertEquals("$base/s/ABC123", resolve("magpie://s/ABC123"))
        assertEquals("$base/o/acme/counts/7", resolve("magpie://o/acme/counts/7"))
        assertEquals("$base/go/counts", resolve("magpie:///go/counts"))
        assertEquals("$base/s/a%20b", resolve("magpie://s/a%20b"))
    }

    @Test
    fun `other hosts, schemes and paths are rejected`() {
        assertNull(resolve("https://evil.example.org/s/ABC"))
        assertNull(resolve("ftp://app.example.com/s/ABC"))
        assertNull(resolve("https://app.example.com/users/edit"))
        assertNull(resolve("https://app.example.com/s/"))
        assertNull(resolve("magpie://settings"))
        assertNull(resolve("not a url"))
    }

    @Test
    fun `dot segments cannot escape the allowed prefixes`() {
        assertNull(resolve("https://app.example.com/s/../users/edit"))
        assertNull(resolve("magpie://o/../../admin"))
        assertEquals("$base/o/acme/items", resolve("https://app.example.com/o/acme/./items"))
    }

    @Test
    fun `trailing slash on the base url is handled`() {
        assertEquals("https://app.example.com/s/Q", DeepLinks.resolve("magpie://s/Q", "https://app.example.com/", host))
    }
}
