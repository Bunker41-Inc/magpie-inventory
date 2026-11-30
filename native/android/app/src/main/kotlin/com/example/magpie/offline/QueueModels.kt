package com.example.magpie.offline

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull

/**
 * One pending offline operation, exactly as the web app recorded it. `payload` is opaque:
 * the native app never interprets inventory data, it only stores and replays it.
 */
@Serializable
data class QueuedOperation(
    /** Client operation id; the server's idempotency key (shared with the web outbox). */
    val id: String,
    val type: String,
    val payload: JsonElement = JsonNull,
    @SerialName("recorded_at") val recordedAt: String,
    /**
     * Organization the device token was configured for when the op was stored. Ops are only
     * replayed with a token for the same organization, so switching organizations never sends
     * one organization's ops with another organization's token. Null = unknown (replayed with
     * whichever token is configured).
     */
    val organization: String? = null,
    /** Monotonic insertion sequence, the tie-breaker for ordering. */
    val seq: Long,
    @SerialName("enqueued_at_ms") val enqueuedAtMs: Long,
)

/** A conflict/rejection reported by the server, kept so a person can see what wasn't applied. */
@Serializable
data class AttentionItem(
    val id: String,
    val type: String,
    /** "conflict" or "rejected". */
    val status: String,
    val code: String? = null,
    val message: String? = null,
    @SerialName("recorded_at") val recordedAt: String,
    @SerialName("received_at_ms") val receivedAtMs: Long,
    val seen: Boolean = false,
)

/** Everything the queue persists, in one JSON document. */
@Serializable
data class QueueState(
    val version: Int = 1,
    val operations: List<QueuedOperation> = emptyList(),
    val attention: List<AttentionItem> = emptyList(),
    @SerialName("next_seq") val nextSeq: Long = 1,
    /** Set on HTTP 401; replay stops until the web view configures a new token. */
    @SerialName("sign_in_required") val signInRequired: Boolean = false,
    @SerialName("consecutive_failures") val consecutiveFailures: Int = 0,
    @SerialName("next_attempt_at_ms") val nextAttemptAtMs: Long = 0,
    @SerialName("last_error") val lastError: String? = null,
)

/** Input from the bridge `enqueue` message. */
data class NewOperation(
    val id: String,
    val type: String,
    val payload: JsonElement,
    val recordedAt: String,
)

/** A per-operation result from `POST /sync/mutations`. */
data class MutationOutcome(
    val id: String,
    val status: String,
    val code: String? = null,
    val message: String? = null,
) {
    companion object {
        const val APPLIED = "applied"
        const val CONFLICT = "conflict"
        const val REJECTED = "rejected"
        val TERMINAL = setOf(APPLIED, CONFLICT, REJECTED)
    }
}

/** Lightweight view of the queue for UI and the bridge `status` reply. */
data class QueueSnapshot(
    val pending: Int,
    val unseenAttention: Int,
    val signInRequired: Boolean,
    val lastError: String?,
)
