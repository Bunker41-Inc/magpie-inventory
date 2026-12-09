package ca.bunker41.magpie.offline

import android.os.Build
import android.util.Log
import ca.bunker41.magpie.AppConfig
import ca.bunker41.magpie.util.Clock
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Android coordinator for the offline queue: owns the store, credentials and replay engine,
 * and wires the replay triggers from docs/NATIVE.md:
 *  - connectivity regained (ConnectivityManager callback, see [ConnectivityMonitor]),
 *  - app foreground (ProcessLifecycleOwner, see MagpieApplication),
 *  - background WorkManager jobs with a network constraint ([ReplayScheduler]).
 * Holds no inventory logic: payloads pass through untouched.
 */
class OfflineSync(
    val store: OfflineQueueStore,
    val credentials: CredentialStore,
    private val engine: ReplayEngine,
    private val scheduler: ReplayScheduler,
    private val notifier: AttentionNotifier,
    private val isOnline: () -> Boolean,
    private val clock: Clock = Clock.System,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val wakeups = Channel<Unit>(Channel.CONFLATED)
    private val forceNext = AtomicBoolean(false)
    private var retryJob: Job? = null

    @Volatile
    var inForeground: Boolean = false

    fun start() {
        scope.launch {
            for (ignored in wakeups) {
                val force = forceNext.getAndSet(false)
                try {
                    replayNow(force)
                } catch (e: Exception) {
                    Log.w(TAG, "Replay failed unexpectedly", e)
                }
            }
        }
        if (store.pendingCount() > 0) {
            scheduler.enqueueOneTime(replace = false)
            scheduler.ensurePeriodic()
        }
    }

    /** Asks the background loop to replay. Requests coalesce; `ignoreBackoff` wins if any asked for it. */
    fun requestReplay(reason: String, ignoreBackoff: Boolean = false) {
        Log.d(TAG, "Replay requested: $reason (ignoreBackoff=$ignoreBackoff)")
        if (ignoreBackoff) forceNext.set(true)
        wakeups.trySend(Unit)
    }

    /** Runs a replay now (also used by [ReplayWorker]). */
    suspend fun replayNow(ignoreBackoff: Boolean): ReplayResult {
        val result = engine.replay(ignoreBackoff)
        Log.d(TAG, "Replay result: $result")
        afterReplay(result)
        return result
    }

    private fun afterReplay(result: ReplayResult) {
        val needsAttention = when (result) {
            is ReplayResult.Finished -> result.conflicts + result.rejected
            is ReplayResult.RetryLater -> result.conflicts + result.rejected
            is ReplayResult.SignInRequired -> result.conflicts + result.rejected
            else -> 0
        }
        // In the foreground the activity shows a banner from the store's snapshots instead.
        if (needsAttention > 0 && !inForeground) notifier.notifyAttention(store.snapshot().unseenAttention)

        when (result) {
            is ReplayResult.RetryLater -> {
                scheduleInProcessRetry(result.nextAttemptAtMs)
                scheduler.enqueueOneTime(replace = false)
            }
            is ReplayResult.BackingOff -> scheduleInProcessRetry(result.untilMs)
            else -> Unit
        }
        if (store.pendingCount() == 0) scheduler.cancelPeriodic() else scheduler.ensurePeriodic()
    }

    private fun scheduleInProcessRetry(atMs: Long) {
        retryJob?.cancel()
        retryJob = scope.launch {
            delay((atMs - clock.nowMs()).coerceAtLeast(0))
            requestReplay("backoff elapsed")
        }
    }

    // ---- bridge API ---------------------------------------------------------

    data class Status(val configured: Boolean, val organization: String?, val pending: Int)

    data class Device(val deviceId: String, val deviceName: String, val platform: String, val appVersion: String)

    /**
     * `configured` is false when there is no token, a 401 was seen, or the token expires within
     * [TOKEN_REFRESH_MARGIN_MS], so the web view fetches and configures a fresh one.
     */
    fun status(): Status {
        val creds = credentials.current()
        val snapshot = store.snapshot()
        val configured = creds != null && !snapshot.signInRequired && !creds.isExpiring(clock.nowMs(), TOKEN_REFRESH_MARGIN_MS)
        return Status(configured, creds?.organization, snapshot.pending)
    }

    fun device(): Device = Device(
        deviceId = credentials.deviceId(),
        deviceName = deviceName(),
        platform = "android",
        appVersion = AppConfig.appVersion,
    )

    suspend fun configure(creds: DeviceCredentials) = withContext(Dispatchers.IO) {
        credentials.save(creds)
        store.resetAuthAndBackoff()
        if (store.pendingCount() > 0) scheduler.enqueueOneTime(replace = true)
        requestReplay("configure", ignoreBackoff = true)
    }

    /** Persists the op (durably) before returning. @return false if the id was already queued. */
    suspend fun enqueue(op: NewOperation): Boolean = withContext(Dispatchers.IO) {
        val stored = store.enqueue(op, credentials.current()?.organization)
        scheduler.enqueueOneTime(replace = false)
        scheduler.ensurePeriodic()
        if (isOnline()) requestReplay("enqueue")
        stored
    }

    /** Sign-out / account switch: wipe the queue, token and organization. */
    suspend fun clear() = withContext(Dispatchers.IO) {
        retryJob?.cancel()
        store.clear()
        credentials.clear()
        scheduler.cancelAll()
        notifier.cancel()
    }

    fun acknowledgeAttention() {
        scope.launch {
            try {
                store.acknowledgeAttention()
            } catch (e: Exception) {
                Log.w(TAG, "Could not persist attention acknowledgement", e)
            }
            notifier.cancel()
        }
    }

    private fun deviceName(): String {
        val manufacturer = Build.MANUFACTURER.orEmpty().replaceFirstChar { it.titlecase(Locale.ROOT) }
        val model = Build.MODEL.orEmpty()
        return when {
            model.startsWith(manufacturer, ignoreCase = true) -> model
            manufacturer.isBlank() -> model.ifBlank { "Android device" }
            else -> "$manufacturer $model"
        }
    }

    companion object {
        private const val TAG = "MagpieOffline"
        const val TOKEN_REFRESH_MARGIN_MS = 24L * 60 * 60 * 1000
    }
}
