package ca.bunker41.magpie.offline

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CredentialStoreTest {
    @Test
    fun `device id is generated once and survives sign-out`() {
        var generated = 0
        val store = CredentialStore(MemorySecretStore()) { "uuid-${++generated}" }
        assertEquals("uuid-1", store.deviceId())
        assertEquals("uuid-1", store.deviceId())
        store.save(DeviceCredentials("t", "/api/v1", "acme", null))
        store.clear()
        assertEquals("uuid-1", store.deviceId())
        assertEquals(1, generated)
    }

    @Test
    fun `credentials round-trip and require token and organization`() {
        val secrets = MemorySecretStore()
        val store = CredentialStore(secrets)
        assertNull(store.current())

        store.save(DeviceCredentials("mgp_1", "/api/v1", "acme", "2027-01-01T00:00:00Z"))
        assertEquals(DeviceCredentials("mgp_1", "/api/v1", "acme", "2027-01-01T00:00:00Z"), store.current())

        secrets.remove(CredentialStore.KEY_ORGANIZATION)
        assertNull(store.current())
    }

    @Test
    fun `expiry check uses a margin and unknown expiry counts as valid`() {
        val creds = DeviceCredentials("t", "/api/v1", "acme", "1970-01-02T00:00:00Z") // t = 86_400_000
        assertFalse(creds.isExpiring(nowMs = 0, marginMs = 1_000))
        assertTrue(creds.isExpiring(nowMs = 86_000_000, marginMs = 1_000_000))
        assertTrue(creds.isExpiring(nowMs = 90_000_000, marginMs = 0))
        assertFalse(creds.copy(expiresAt = null).isExpiring(Long.MAX_VALUE / 2, 0))
        assertFalse(creds.copy(expiresAt = "soon").isExpiring(Long.MAX_VALUE / 2, 0))
    }
}
