package com.example.magpie.offline

import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException

class OfflineQueueStoreTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val clock = FakeClock()

    private fun op(id: String, recordedAt: String, payload: Int = 1) = NewOperation(
        id = id,
        type = "count_entry.create",
        payload = buildJsonObject { put("count_id", 7); put("quantity", payload) },
        recordedAt = recordedAt,
    )

    @Test
    fun `replays in recorded_at order regardless of enqueue order and offset format`() {
        val store = OfflineQueueStore(MemoryTextFile(), clock)
        store.enqueue(op("c", "2026-11-11T10:00:03Z"), "acme")
        store.enqueue(op("a", "2026-11-11T10:00:01.000Z"), "acme")
        // 09:00:02-01:00 == 10:00:02Z: sorts between a and c even though it's a different string format.
        store.enqueue(op("b", "2026-11-11T09:00:02-01:00"), "acme")

        assertEquals(listOf("a", "b", "c"), store.nextBatch("acme", 100).map { it.id })
    }

    @Test
    fun `equal timestamps keep insertion order and unparseable timestamps fall back to enqueue time`() {
        val store = OfflineQueueStore(MemoryTextFile(), clock)
        clock.now = 1_000
        store.enqueue(op("first", "1970-01-01T00:00:05Z"), null)
        store.enqueue(op("second", "1970-01-01T00:00:05Z"), null)
        clock.now = 2_000 // enqueued at t=2s, so it sorts before the t=5s ops
        store.enqueue(op("garbled", "not a date"), null)

        assertEquals(listOf("garbled", "first", "second"), store.nextBatch(null, 100).map { it.id })
    }

    @Test
    fun `batch size is respected`() {
        val store = OfflineQueueStore(MemoryTextFile(), clock)
        repeat(5) { store.enqueue(op("op$it", "2026-11-11T10:00:0${it}Z"), null) }
        assertEquals(listOf("op0", "op1", "op2"), store.nextBatch(null, 3).map { it.id })
    }

    @Test
    fun `re-enqueueing the same id is a no-op that keeps the first copy`() {
        val store = OfflineQueueStore(MemoryTextFile(), clock)
        assertTrue(store.enqueue(op("dup", "2026-11-11T10:00:00Z", payload = 1), null))
        assertFalse(store.enqueue(op("dup", "2026-11-11T10:00:09Z", payload = 2), null))
        val only = store.state().operations.single()
        assertEquals(JsonPrimitive(1), (only.payload as kotlinx.serialization.json.JsonObject)["quantity"])
    }

    @Test
    fun `operations survive a restart and payloads round-trip untouched`() {
        val file = AtomicTextFile(File(tmp.root, "offline/queue.json"))
        val payload = buildJsonObject {
            put("count_id", 7)
            put("note", "émoji ✓ \"quoted\"")
            put("quantity", "1.250")
        }
        OfflineQueueStore(file, clock).enqueue(NewOperation("x", "adjustment.create", payload, "2026-11-11T10:00:00Z"), "acme")

        val reopened = OfflineQueueStore(file, clock)
        val restored = reopened.state().operations.single()
        assertEquals("x", restored.id)
        assertEquals("acme", restored.organization)
        assertEquals(payload, restored.payload)
        assertEquals(1, reopened.pendingCount())
    }

    @Test
    fun `outcomes remove applied conflict and rejected ops and log only conflicts and rejections`() {
        val store = OfflineQueueStore(MemoryTextFile(), clock)
        listOf("a", "b", "c", "d", "e").forEachIndexed { i, id -> store.enqueue(op(id, "2026-11-11T10:00:0${i}Z"), null) }

        val summary = store.applyOutcomes(
            listOf(
                MutationOutcome("a", "applied"),
                MutationOutcome("b", "conflict", code = "stale_quantity", message = "Quantity changed on the server"),
                MutationOutcome("c", "rejected", code = "not_found", message = "Item no longer exists"),
                MutationOutcome("d", "pending"), // not a terminal outcome: keep
                MutationOutcome("zzz", "applied"), // not queued: ignored
            )
        )

        assertEquals(OfflineQueueStore.AppliedSummary(applied = 1, conflicts = 1, rejected = 1), summary)
        assertEquals(listOf("d", "e"), store.state().operations.map { it.id })
        val attention = store.state().attention
        assertEquals(listOf("b" to "conflict", "c" to "rejected"), attention.map { it.id to it.status })
        assertEquals("Quantity changed on the server", attention[0].message)
        assertEquals(2, store.snapshot().unseenAttention)

        store.acknowledgeAttention()
        assertEquals(0, store.snapshot().unseenAttention)
        assertEquals(2, store.state().attention.size)
    }

    @Test
    fun `attention log is capped`() {
        val store = OfflineQueueStore(MemoryTextFile(), clock, maxAttentionItems = 3)
        repeat(5) { store.enqueue(op("op$it", "2026-11-11T10:00:0${it}Z"), null) }
        store.applyOutcomes((0 until 5).map { MutationOutcome("op$it", "rejected") })
        assertEquals(listOf("op2", "op3", "op4"), store.state().attention.map { it.id })
    }

    @Test
    fun `a failed write leaves memory unchanged and surfaces the error`() {
        val file = MemoryTextFile()
        val store = OfflineQueueStore(file, clock)
        store.enqueue(op("ok", "2026-11-11T10:00:00Z"), null)
        file.failWrites = true
        try {
            store.enqueue(op("lost", "2026-11-11T10:00:01Z"), null)
            fail("expected IOException")
        } catch (_: IOException) {
        }
        assertEquals(listOf("ok"), store.state().operations.map { it.id })
    }

    @Test
    fun `failure backoff grows exponentially and is reset by a server answer`() {
        val store = OfflineQueueStore(MemoryTextFile(), clock)
        store.enqueue(op("a", "2026-11-11T10:00:00Z"), null)
        val backoff = Backoff(baseMs = 1_000, maxMs = 5_000)

        assertEquals(clock.now + 1_000, store.recordFailure("HTTP 503", backoff))
        assertEquals(clock.now + 2_000, store.recordFailure("HTTP 503", backoff))
        assertEquals(clock.now + 4_000, store.recordFailure("HTTP 503", backoff))
        assertEquals(clock.now + 5_000, store.recordFailure("HTTP 503", backoff)) // capped
        assertEquals(4, store.state().consecutiveFailures)
        assertEquals("HTTP 503", store.snapshot().lastError)

        store.applyOutcomes(listOf(MutationOutcome("a", "applied")))
        assertEquals(0, store.state().consecutiveFailures)
        assertEquals(0L, store.state().nextAttemptAtMs)
        assertNull(store.snapshot().lastError)
    }

    @Test
    fun `clear wipes operations, attention and auth state from memory and disk`() {
        val file = AtomicTextFile(File(tmp.root, "queue.json"))
        val store = OfflineQueueStore(file, clock)
        store.enqueue(op("a", "2026-11-11T10:00:00Z"), "acme")
        store.enqueue(op("b", "2026-11-11T10:00:01Z"), "acme")
        store.applyOutcomes(listOf(MutationOutcome("a", "rejected")))
        store.markSignInRequired("HTTP 401")

        store.clear()

        assertEquals(QueueState(), store.state())
        assertEquals(QueueSnapshot(0, 0, false, null), store.snapshots.value)
        assertEquals(0, OfflineQueueStore(file, clock).pendingCount())
    }

    @Test
    fun `an unreadable file is quarantined, not silently overwritten`() {
        val dir = tmp.newFolder()
        val target = File(dir, "queue.json").apply { writeText("{ this is not json") }
        val store = OfflineQueueStore(AtomicTextFile(target), clock)
        assertEquals(0, store.pendingCount())
        assertTrue(dir.listFiles()!!.any { it.name.startsWith("queue.json.corrupt-") })
    }

    @Test
    fun `ops are only batched for their own organization`() {
        val store = OfflineQueueStore(MemoryTextFile(), clock)
        store.enqueue(op("a1", "2026-11-11T10:00:00Z"), "acme")
        store.enqueue(op("b1", "2026-11-11T10:00:01Z"), "globex")
        store.enqueue(op("u1", "2026-11-11T10:00:02Z"), null)
        assertEquals(listOf("a1", "u1"), store.nextBatch("acme", 100).map { it.id })
        assertEquals(listOf("b1", "u1"), store.nextBatch("globex", 100).map { it.id })
    }
}
