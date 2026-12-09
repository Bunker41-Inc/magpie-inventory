package ca.bunker41.magpie.offline

import ca.bunker41.magpie.util.Clock
import ca.bunker41.magpie.util.Timestamps
import ca.bunker41.magpie.util.Urls
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.addJsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import java.io.IOException

/**
 * Replays the native offline queue to `POST {base}{api_base}/sync/mutations` (docs/NATIVE.md):
 *
 * 1. Pending ops are sent in `recorded_at` order, at most [batchSize] per request, with
 *    `sent_at` = device now. Batches are sent one after another; a failed batch stops the run.
 * 2. `applied` / `conflict` / `rejected` results remove the op (conflicts and rejections are
 *    copied to the "needs attention" log). Network errors, 5xx and any other unexpected
 *    response keep every op and schedule an exponential backoff.
 * 3. HTTP 401 keeps the queue, marks "sign-in required" and stops until a new token is
 *    configured.
 * 4. Nothing is dropped without a server outcome (only [OfflineQueueStore.clear] drops ops).
 *
 * Runs are serialized with a mutex, so concurrent triggers (connectivity, foreground,
 * WorkManager) never send the same batch twice in parallel from this process.
 */
class ReplayEngine(
    private val store: OfflineQueueStore,
    private val credentials: CredentialStore,
    private val transport: SyncTransport,
    private val baseUrl: String,
    private val clock: Clock = Clock.System,
    private val backoff: Backoff = Backoff(),
    private val batchSize: Int = 100,
    private val maxBatchesPerRun: Int = 50,
) {
    private val mutex = Mutex()

    /**
     * @param ignoreBackoff true when the trigger itself is evidence that retrying now makes sense
     *  (connectivity regained, new token configured, or WorkManager — which applies its own
     *  backoff policy).
     */
    suspend fun replay(ignoreBackoff: Boolean = false): ReplayResult = mutex.withLock { replayLocked(ignoreBackoff) }

    private suspend fun replayLocked(ignoreBackoff: Boolean): ReplayResult {
        val creds = credentials.current() ?: return ReplayResult.NotConfigured(store.pendingCount())
        val initial = store.state()
        if (initial.signInRequired) return ReplayResult.SignInRequired(initial.operations.size)
        if (initial.operations.isEmpty()) return ReplayResult.NothingPending
        if (!ignoreBackoff && clock.nowMs() < initial.nextAttemptAtMs) {
            return ReplayResult.BackingOff(initial.nextAttemptAtMs, initial.operations.size)
        }

        val url = Urls.apiUrl(baseUrl, creds.apiBase, "/sync/mutations")
        var applied = 0
        var conflicts = 0
        var rejected = 0

        repeat(maxBatchesPerRun) {
            val batch = store.nextBatch(creds.organization, batchSize)
            if (batch.isEmpty()) return ReplayResult.Finished(applied, conflicts, rejected, store.pendingCount())

            val response = send(url, creds.token, encodeBatch(batch))
            when {
                response is TransportResponse.NetworkFailure ->
                    return retryLater("network: ${response.error.javaClass.simpleName}", applied, conflicts, rejected)

                response is TransportResponse.Http && response.code == 401 -> {
                    store.markSignInRequired("HTTP 401")
                    return ReplayResult.SignInRequired(store.pendingCount(), applied, conflicts, rejected)
                }

                response is TransportResponse.Http && response.code in 200..299 -> {
                    val outcomes = parseOutcomes(response.body)
                        ?: return retryLater("unreadable response", applied, conflicts, rejected)
                    val batchIds = batch.mapTo(HashSet()) { it.id }
                    val summary = store.applyOutcomes(outcomes.filter { it.id in batchIds })
                    applied += summary.applied
                    conflicts += summary.conflicts
                    rejected += summary.rejected
                    val progressed = summary.applied + summary.conflicts + summary.rejected
                    // The server answered but gave no outcome for any op in this batch: don't
                    // spin; keep them and try again later.
                    if (progressed == 0) return retryLater("no outcome for ${batch.size} ops", applied, conflicts, rejected)
                }

                response is TransportResponse.Http ->
                    return retryLater("HTTP ${response.code}", applied, conflicts, rejected)
            }
        }
        return ReplayResult.Finished(applied, conflicts, rejected, store.pendingCount())
    }

    private fun retryLater(reason: String, applied: Int, conflicts: Int, rejected: Int): ReplayResult {
        val next = store.recordFailure(reason, backoff)
        return ReplayResult.RetryLater(reason, next, store.pendingCount(), applied, conflicts, rejected)
    }

    private suspend fun send(url: String, token: String, body: String): TransportResponse =
        try {
            transport.postJson(url, token, body)
        } catch (e: CancellationException) {
            throw e
        } catch (e: IOException) {
            TransportResponse.NetworkFailure(e)
        } catch (e: Exception) {
            // e.g. a malformed URL: treat like a failed attempt (keep ops, back off).
            TransportResponse.NetworkFailure(IOException(e))
        }

    internal fun encodeBatch(batch: List<QueuedOperation>): String = buildJsonObject {
        putJsonArray("mutations") {
            batch.forEach { op ->
                addJsonObject {
                    put("id", op.id)
                    put("type", op.type)
                    put("payload", op.payload)
                    put("recorded_at", op.recordedAt)
                }
            }
        }
        put("sent_at", Timestamps.iso(clock.nowMs()))
    }.toString()

    companion object {
        /** Parses `{ results: [{ id, status, code?, message? }] }`; null if the shape is wrong. */
        fun parseOutcomes(body: String): List<MutationOutcome>? = try {
            val root = OfflineQueueStore.json.parseToJsonElement(body) as? JsonObject
            val results = root?.get("results") as? JsonArray
            results?.mapNotNull { element ->
                val obj = element as? JsonObject ?: return@mapNotNull null
                val id = (obj["id"] as? JsonPrimitive)?.contentOrNull ?: return@mapNotNull null
                val status = (obj["status"] as? JsonPrimitive)?.contentOrNull ?: return@mapNotNull null
                MutationOutcome(
                    id = id,
                    status = status,
                    code = (obj["code"] as? JsonPrimitive)?.contentOrNull,
                    message = (obj["message"] as? JsonPrimitive)?.contentOrNull,
                )
            }
        } catch (_: Exception) {
            null
        }
    }
}

sealed interface ReplayResult {
    data object NothingPending : ReplayResult

    data class NotConfigured(val pending: Int) : ReplayResult

    data class SignInRequired(
        val pending: Int,
        val applied: Int = 0,
        val conflicts: Int = 0,
        val rejected: Int = 0,
    ) : ReplayResult

    data class BackingOff(val untilMs: Long, val pending: Int) : ReplayResult

    /** All batches answered. `remaining` > 0 only for ops waiting for another organization's token. */
    data class Finished(val applied: Int, val conflicts: Int, val rejected: Int, val remaining: Int) : ReplayResult

    data class RetryLater(
        val reason: String,
        val nextAttemptAtMs: Long,
        val pending: Int,
        val applied: Int = 0,
        val conflicts: Int = 0,
        val rejected: Int = 0,
    ) : ReplayResult
}
