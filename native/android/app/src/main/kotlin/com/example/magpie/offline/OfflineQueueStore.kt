package com.example.magpie.offline

import com.example.magpie.util.Clock
import com.example.magpie.util.Timestamps
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.json.Json
import java.io.IOException

/**
 * Durable native copy of pending offline operations (plain Kotlin; no Android APIs).
 *
 * Storage choice: one JSON document written atomically (temp file + fsync + rename) rather
 * than Room. The queue is small (operations recorded while offline), is always read and
 * replayed in full order, and the payloads are opaque JSON that we must round-trip
 * byte-for-byte without a schema. A file needs no migrations, no annotation processor, and
 * this class stays testable on the plain JVM.
 *
 * Every mutation computes the new state, persists it, and only then publishes it in memory,
 * so a failed write never leaves memory and disk disagreeing.
 */
class OfflineQueueStore(
    private val file: TextFile,
    private val clock: Clock = Clock.System,
    private val maxAttentionItems: Int = 50,
) {
    private val lock = Any()
    private var state: QueueState = load()
    private val _snapshots = MutableStateFlow(snapshotOf(state))

    /** Emits after every persisted change. */
    val snapshots: StateFlow<QueueSnapshot> = _snapshots.asStateFlow()

    fun state(): QueueState = synchronized(lock) { state }

    fun snapshot(): QueueSnapshot = synchronized(lock) { snapshotOf(state) }

    fun pendingCount(): Int = synchronized(lock) { state.operations.size }

    /**
     * Persists an operation. Re-enqueueing an id that is already pending is a no-op (the id is
     * the idempotency key, so the first copy is kept with its original position).
     * @return true when stored now, false when it was already pending.
     */
    @Throws(IOException::class)
    fun enqueue(op: NewOperation, organization: String?): Boolean = synchronized(lock) {
        require(op.id.isNotBlank()) { "Operation id is required" }
        if (state.operations.any { it.id == op.id }) return false
        val queued = QueuedOperation(
            id = op.id,
            type = op.type,
            payload = op.payload,
            recordedAt = op.recordedAt,
            organization = organization,
            seq = state.nextSeq,
            enqueuedAtMs = clock.nowMs(),
        )
        commit(state.copy(operations = state.operations + queued, nextSeq = state.nextSeq + 1))
        true
    }

    /** The next operations to replay for [organization], in `recorded_at` order. */
    fun nextBatch(organization: String?, limit: Int): List<QueuedOperation> = synchronized(lock) {
        replayOrder(state.operations.filter { it.organization == null || it.organization == organization }).take(limit)
    }

    /**
     * Removes every operation that received a terminal outcome (applied / conflict / rejected).
     * Conflicts and rejections are copied to the "needs attention" log first. Outcomes with any
     * other status, or for ids that aren't pending, are ignored, so those operations stay queued.
     * Resets the failure/backoff state because the server answered.
     */
    @Throws(IOException::class)
    fun applyOutcomes(outcomes: List<MutationOutcome>): AppliedSummary = synchronized(lock) {
        val terminal = outcomes.filter { it.status in MutationOutcome.TERMINAL }.associateBy { it.id }
        val removed = state.operations.filter { it.id in terminal }
        val now = clock.nowMs()
        val newAttention = removed.mapNotNull { op ->
            val outcome = terminal.getValue(op.id)
            if (outcome.status == MutationOutcome.APPLIED) null
            else AttentionItem(op.id, op.type, outcome.status, outcome.code, outcome.message, op.recordedAt, now)
        }
        commit(
            state.copy(
                operations = state.operations.filterNot { it.id in terminal },
                attention = (state.attention + newAttention).takeLast(maxAttentionItems),
                consecutiveFailures = 0,
                nextAttemptAtMs = 0,
                lastError = null,
            )
        )
        AppliedSummary(
            applied = removed.count { terminal.getValue(it.id).status == MutationOutcome.APPLIED },
            conflicts = newAttention.count { it.status == MutationOutcome.CONFLICT },
            rejected = newAttention.count { it.status == MutationOutcome.REJECTED },
        )
    }

    /** Network error / 5xx / unexpected response: keep everything and back off exponentially. */
    @Throws(IOException::class)
    fun recordFailure(error: String, backoff: Backoff): Long = synchronized(lock) {
        val failures = state.consecutiveFailures + 1
        val next = clock.nowMs() + backoff.delayFor(failures)
        commit(state.copy(consecutiveFailures = failures, nextAttemptAtMs = next, lastError = error))
        next
    }

    /** HTTP 401: keep the queue and stop replaying until a new token is configured. */
    @Throws(IOException::class)
    fun markSignInRequired(error: String) {
        synchronized(lock) { commit(state.copy(signInRequired = true, lastError = error)) }
    }

    /** A new token was configured: replay may resume immediately. */
    @Throws(IOException::class)
    fun resetAuthAndBackoff() {
        synchronized(lock) {
            if (!state.signInRequired && state.consecutiveFailures == 0 && state.nextAttemptAtMs == 0L) return
            commit(state.copy(signInRequired = false, consecutiveFailures = 0, nextAttemptAtMs = 0, lastError = null))
        }
    }

    /** The person has seen the "needs attention" list. */
    @Throws(IOException::class)
    fun acknowledgeAttention() {
        synchronized(lock) {
            if (state.attention.none { !it.seen }) return
            commit(state.copy(attention = state.attention.map { it.copy(seen = true) }))
        }
    }

    /** Explicit sign-out: the only path that drops operations without a server outcome. */
    fun clear() {
        synchronized(lock) {
            file.delete()
            publish(QueueState())
        }
    }

    private fun commit(newState: QueueState) {
        file.write(json.encodeToString(QueueState.serializer(), newState))
        publish(newState)
    }

    private fun publish(newState: QueueState) {
        state = newState
        _snapshots.value = snapshotOf(newState)
    }

    private fun load(): QueueState {
        val text = try {
            file.read()
        } catch (_: IOException) {
            null
        } ?: return QueueState()
        return try {
            json.decodeFromString(QueueState.serializer(), text)
        } catch (_: Exception) {
            // Unreadable (should not happen with atomic writes). Keep the bytes aside rather
            // than overwriting them on the next write.
            file.quarantine()
            QueueState()
        }
    }

    data class AppliedSummary(val applied: Int, val conflicts: Int, val rejected: Int)

    companion object {
        internal val json = Json {
            ignoreUnknownKeys = true
            encodeDefaults = true
            explicitNulls = false
        }

        fun snapshotOf(state: QueueState) = QueueSnapshot(
            pending = state.operations.size,
            unseenAttention = state.attention.count { !it.seen },
            signInRequired = state.signInRequired,
            lastError = state.lastError,
        )

        /**
         * Replay order: `recorded_at` ascending (parsed as an instant, so "Z" and "+00:00"
         * compare correctly); unparseable timestamps fall back to the time the op was stored;
         * ties keep insertion order.
         */
        fun replayOrder(ops: List<QueuedOperation>): List<QueuedOperation> =
            ops.sortedWith(compareBy<QueuedOperation>({ Timestamps.parseMs(it.recordedAt) ?: it.enqueuedAtMs }, { it.seq }))
    }
}

/** Exponential backoff for failed replays: base * 2^(failures-1), capped. */
data class Backoff(
    val baseMs: Long = 5_000,
    val maxMs: Long = 15 * 60_000,
) {
    fun delayFor(failures: Int): Long {
        if (failures <= 0) return 0
        val shift = (failures - 1).coerceAtMost(30)
        val delay = baseMs * (1L shl shift)
        return if (delay <= 0 || delay > maxMs) maxMs else delay
    }
}
