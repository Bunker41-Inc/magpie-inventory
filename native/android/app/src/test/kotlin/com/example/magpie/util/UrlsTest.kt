package com.example.magpie.util

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UrlsTest {
    private val base = "http://10.0.2.2:3000"

    @Test
    fun `api url from the server's relative api_base`() {
        assertEquals("$base/api/v1/sync/mutations", Urls.apiUrl(base, "/api/v1", "/sync/mutations"))
        assertEquals("$base/api/v1/sync/mutations", Urls.apiUrl("$base/", "/api/v1/", "/sync/mutations"))
        assertEquals("$base/api/v2/sync/mutations", Urls.apiUrl(base, "api/v2", "/sync/mutations"))
    }

    @Test
    fun `missing api_base falls back to the documented default`() {
        assertEquals("$base/api/v1/sync/mutations", Urls.apiUrl(base, null, "/sync/mutations"))
        assertEquals("$base/api/v1/sync/mutations", Urls.apiUrl(base, "  ", "/sync/mutations"))
    }

    @Test
    fun `absolute api_base is only used on the same origin so the token never leaves it`() {
        assertEquals("$base/api/v1/sync/mutations", Urls.apiUrl(base, "http://10.0.2.2:3000/api/v1", "/sync/mutations"))
        assertEquals("$base/api/v1/sync/mutations", Urls.apiUrl(base, "https://attacker.example/api/v1", "/sync/mutations"))
    }

    @Test
    fun `origin and join`() {
        assertEquals("https://app.example.com", Urls.origin("HTTPS://App.Example.com/o/acme"))
        assertEquals("http://10.0.2.2:3000", Urls.origin("http://10.0.2.2:3000/"))
        assertNull(Urls.origin("magpie://s/1"))
        assertEquals("$base/go/home", Urls.join("$base/", "/go/home"))
        assertEquals("$base/go/home", Urls.join(base, "go/home"))
    }

    @Test
    fun `timestamps parse Z and offsets and format as UTC`() {
        assertEquals(Timestamps.parseMs("2026-11-11T10:00:00Z"), Timestamps.parseMs("2026-11-11T11:00:00+01:00"))
        assertNull(Timestamps.parseMs("yesterday"))
        assertNull(Timestamps.parseMs(null))
        assertEquals("1970-01-01T00:00:01.500Z", Timestamps.iso(1_500))
    }
}
