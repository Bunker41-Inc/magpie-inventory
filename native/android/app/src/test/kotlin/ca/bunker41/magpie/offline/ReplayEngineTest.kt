package ca.bunker41.magpie.offline

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.util.concurrent.TimeUnit

/**
 * Replay rules from docs/NATIVE.md, exercised against a real HTTP server (MockWebServer) through
 * the production OkHttp transport.
 */
class ReplayEngineTest {
    private lateinit var server: MockWebServer
    private val clock = FakeClock()
    private val backoff = Backoff(baseMs = 5_000, maxMs = 60_000)
    private lateinit var store: OfflineQueueStore
    private lateinit var secrets: MemorySecretStore
    private lateinit var credentials: CredentialStore
    private lateinit var engine: ReplayEngine

    @Before
    fun setUp() {
        server = MockWebServer().apply { start() }
        store = OfflineQueueStore(MemoryTextFile(), clock)
        secrets = MemorySecretStore()
        credentials = CredentialStore(secrets) { "device-uuid" }
        engine = engineFor(baseUrl = server.url("/").toString().trimEnd('/'))
        configure("acme", token = "mgp_token_1")
    }

    @After
    fun tearDown() {
        server.close()
    }

    private fun engineFor(baseUrl: String, batchSize: Int = 100) = ReplayEngine(
        store = store,
        credentials = credentials,
        transport = OkHttpSyncTransport(userAgent = "Magpie Android/test"),
        baseUrl = baseUrl,
        clock = clock,
        backoff = backoff,
        batchSize = batchSize,
    )

    private fun configure(organization: String, token: String) {
        credentials.save(DeviceCredentials(token, "/api/v1", organization, "2027-02-09T10:00:00Z"))
        store.resetAuthAndBackoff()
    }

    private fun enqueue(id: String, second: Int, organization: String? = "acme") {
        store.enqueue(
            NewOperation(id, "count_entry.create", buildJsonObject { put("count_id", 1); put("code", id) }, "2026-11-11T10:%02d:%02dZ".format(second / 60, second % 60)),
            organization,
        )
    }

    private fun results(vararg pairs: Pair<String, String>): MockResponse = MockResponse(
        code = 200,
        body = buildJsonObject {
            put("results", JsonArray(pairs.map { (id, status) ->
                buildJsonObject {
                    put("id", id)
                    put("status", status)
                    if (status != "applied") {
                        put("code", "code_$status")
                        put("message", "Server says $status")
                    }
                }
            }))
        }.toString(),
    )

    private fun RecordedRequest.json(): JsonObject = Json.parseToJsonElement(body!!.utf8()).jsonObject
    private fun RecordedRequest.ids(): List<String> = json()["mutations"]!!.jsonArray.map { it.jsonObject["id"]!!.jsonPrimitive.content }
    private fun take(): RecordedRequest = server.takeRequest(5, TimeUnit.SECONDS)!!

    @Test
    fun `posts pending ops in recorded_at order with bearer token and sent_at`() = runBlocking {
        enqueue("third", 3)
        enqueue("first", 1)
        enqueue("second", 2)
        server.enqueue(results("first" to "applied", "second" to "applied", "third" to "applied"))

        val result = engine.replay()

        assertEquals(ReplayResult.Finished(applied = 3, conflicts = 0, rejected = 0, remaining = 0), result)
        val request = take()
        assertEquals("POST", request.method)
        assertEquals("/api/v1/sync/mutations", request.url.encodedPath)
        assertEquals("Bearer mgp_token_1", request.headers["Authorization"])
        assertEquals(listOf("first", "second", "third"), request.ids())
        val body = request.json()
        assertEquals(JsonPrimitive("2025-11-11T10:00:00Z"), body["sent_at"])
        val first = body["mutations"]!!.jsonArray[0].jsonObject
        assertEquals(setOf("id", "type", "payload", "recorded_at"), first.keys)
        assertEquals("count_entry.create", first["type"]!!.jsonPrimitive.content)
        assertEquals(0, store.pendingCount())
    }

    @Test
    fun `sends at most 100 ops per request, in order, across sequential batches`() = runBlocking {
        repeat(150) { enqueue("op%03d".format(it), it) }
        server.enqueue(results(*(0 until 100).map { "op%03d".format(it) to "applied" }.toTypedArray()))
        server.enqueue(results(*(100 until 150).map { "op%03d".format(it) to "applied" }.toTypedArray()))

        val result = engine.replay()

        assertEquals(ReplayResult.Finished(150, 0, 0, 0), result)
        val firstBatch = take().ids()
        val secondBatch = take().ids()
        assertEquals((0 until 100).map { "op%03d".format(it) }, firstBatch)
        assertEquals((100 until 150).map { "op%03d".format(it) }, secondBatch)
        assertEquals(2, server.requestCount)
    }

    @Test
    fun `applied, conflict and rejected are removed while other statuses and missing results are kept`() = runBlocking {
        enqueue("applied", 1)
        enqueue("conflict", 2)
        enqueue("rejected", 3)
        enqueue("weird", 4)
        enqueue("missing", 5)
        server.enqueue(results("applied" to "applied", "conflict" to "conflict", "rejected" to "rejected", "weird" to "queued"))
        // Second batch (only "weird" and "missing" left) gets no outcomes -> stop and back off.
        server.enqueue(results())

        val result = engine.replay()

        assertTrue(result is ReplayResult.RetryLater)
        result as ReplayResult.RetryLater
        assertEquals(1, result.applied)
        assertEquals(1, result.conflicts)
        assertEquals(1, result.rejected)
        assertEquals(listOf("weird", "missing"), store.state().operations.map { it.id })
        val attention = store.state().attention
        assertEquals(listOf("conflict", "rejected"), attention.map { it.id })
        assertEquals("Server says conflict", attention[0].message)
        assertEquals("code_rejected", attention[1].code)
    }

    @Test
    fun `network error keeps every op and backs off exponentially`() = runBlocking {
        enqueue("a", 1)
        enqueue("b", 2)
        val port = server.port
        server.close() // connection refused from now on
        val offline = engineFor("http://127.0.0.1:$port")

        val first = offline.replay()
        assertTrue(first is ReplayResult.RetryLater)
        assertEquals(clock.now + 5_000, (first as ReplayResult.RetryLater).nextAttemptAtMs)
        assertEquals(listOf("a", "b"), store.state().operations.map { it.id })

        // Before the backoff elapses, ordinary triggers don't hit the network.
        clock.advance(1_000)
        val waiting = offline.replay()
        assertEquals(ReplayResult.BackingOff(clock.now + 4_000, 2), waiting)

        // Connectivity-regained style triggers bypass the backoff; the delay doubles.
        val second = offline.replay(ignoreBackoff = true)
        assertEquals(clock.now + 10_000, (second as ReplayResult.RetryLater).nextAttemptAtMs)
        assertEquals(2, store.state().consecutiveFailures)
        assertEquals(2, store.pendingCount())
    }

    @Test
    fun `5xx keeps every op and backs off and a later success resets the backoff`() = runBlocking {
        enqueue("a", 1)
        server.enqueue(MockResponse(code = 503, body = "Service Unavailable"))

        val failed = engine.replay()
        assertEquals("HTTP 503", (failed as ReplayResult.RetryLater).reason)
        assertEquals(1, store.pendingCount())
        assertEquals(1, store.state().consecutiveFailures)

        clock.advance(5_000)
        server.enqueue(results("a" to "applied"))
        assertEquals(ReplayResult.Finished(1, 0, 0, 0), engine.replay())
        assertEquals(0, store.state().consecutiveFailures)
        assertEquals(0L, store.state().nextAttemptAtMs)
    }

    @Test
    fun `other unexpected responses never drop ops`() = runBlocking {
        enqueue("a", 1)
        server.enqueue(MockResponse(code = 422, body = """{"error":{"code":"invalid"}}"""))
        server.enqueue(MockResponse(code = 200, body = "<html>not json</html>"))
        server.enqueue(MockResponse(code = 200, body = """{"unexpected":true}"""))

        assertEquals("HTTP 422", (engine.replay() as ReplayResult.RetryLater).reason)
        assertEquals("unreadable response", (engine.replay(ignoreBackoff = true) as ReplayResult.RetryLater).reason)
        assertEquals("unreadable response", (engine.replay(ignoreBackoff = true) as ReplayResult.RetryLater).reason)
        assertEquals(1, store.pendingCount())
    }

    @Test
    fun `401 keeps the queue, marks sign-in required and stops until a new token is configured`() = runBlocking {
        enqueue("a", 1)
        enqueue("b", 2)
        server.enqueue(MockResponse(code = 401, body = """{"error":{"code":"unauthorized"}}"""))

        val result = engine.replay()

        assertEquals(ReplayResult.SignInRequired(pending = 2), result)
        assertTrue(store.snapshot().signInRequired)
        assertEquals(2, store.pendingCount())
        assertEquals(1, server.requestCount)

        // No retries while sign-in is required — not even forced ones.
        assertEquals(ReplayResult.SignInRequired(pending = 2), engine.replay(ignoreBackoff = true))
        clock.advance(24 * 60 * 60 * 1000L)
        assertEquals(ReplayResult.SignInRequired(pending = 2), engine.replay())
        assertEquals(1, server.requestCount)

        // The web view configures a fresh token -> replay resumes with it.
        configure("acme", token = "mgp_token_2")
        assertFalse(store.snapshot().signInRequired)
        server.enqueue(results("a" to "applied", "b" to "applied"))
        assertEquals(ReplayResult.Finished(2, 0, 0, 0), engine.replay())
        take() // the 401 request
        assertEquals("Bearer mgp_token_2", take().headers["Authorization"])
    }

    @Test
    fun `not configured means nothing is sent and nothing is dropped`() = runBlocking {
        credentials.clear()
        enqueue("a", 1, organization = null)
        assertEquals(ReplayResult.NotConfigured(pending = 1), engine.replay())
        assertEquals(0, server.requestCount)
        assertEquals(1, store.pendingCount())
    }

    @Test
    fun `empty queue does not hit the server`() = runBlocking {
        assertEquals(ReplayResult.NothingPending, engine.replay())
        assertEquals(0, server.requestCount)
    }

    @Test
    fun `ops recorded for another organization wait for that organization's token`() = runBlocking {
        enqueue("acme-op", 1, organization = "acme")
        enqueue("globex-op", 2, organization = "globex")
        server.enqueue(results("acme-op" to "applied"))

        assertEquals(ReplayResult.Finished(1, 0, 0, remaining = 1), engine.replay())
        assertEquals(listOf("acme-op"), take().ids())

        configure("globex", token = "mgp_globex")
        server.enqueue(results("globex-op" to "applied"))
        assertEquals(ReplayResult.Finished(1, 0, 0, remaining = 0), engine.replay())
        val request = take()
        assertEquals(listOf("globex-op"), request.ids())
        assertEquals("Bearer mgp_globex", request.headers["Authorization"])
    }

    @Test
    fun `clear wipes queue, token and organization but keeps the device id`() = runBlocking {
        val deviceId = credentials.deviceId()
        enqueue("a", 1)
        server.enqueue(MockResponse(code = 401))
        engine.replay()

        store.clear()
        credentials.clear()

        assertEquals(0, store.pendingCount())
        assertFalse(store.snapshot().signInRequired)
        assertNull(credentials.current())
        assertNull(secrets.get(CredentialStore.KEY_TOKEN))
        assertNull(secrets.get(CredentialStore.KEY_ORGANIZATION))
        assertEquals(deviceId, credentials.deviceId())
        assertEquals(ReplayResult.NotConfigured(pending = 0), engine.replay())
    }

    @Test
    fun `transport exceptions are treated as retryable failures`() = runBlocking {
        enqueue("a", 1)
        val throwing = ReplayEngine(store, credentials, object : SyncTransport {
            override suspend fun postJson(url: String, bearerToken: String, body: String): TransportResponse =
                throw IllegalStateException("boom")
        }, "http://localhost:3000", clock, backoff)

        val result = throwing.replay()

        assertTrue(result is ReplayResult.RetryLater)
        assertEquals(1, store.pendingCount())
    }

    @Test
    fun `parseOutcomes reads ids, statuses and messages and rejects malformed bodies`() {
        val parsed = ReplayEngine.parseOutcomes(
            """{"results":[{"id":"a","status":"applied","data":{"x":1},"replayed":true},
               {"id":"b","status":"conflict","code":"stale_quantity","message":"Changed"},
               {"status":"applied"}, 42]}"""
        )
        assertNotNull(parsed)
        assertEquals(
            listOf(MutationOutcome("a", "applied"), MutationOutcome("b", "conflict", "stale_quantity", "Changed")),
            parsed,
        )
        assertNull(ReplayEngine.parseOutcomes("[]"))
        assertNull(ReplayEngine.parseOutcomes("nope"))
    }
}
