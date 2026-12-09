package ca.bunker41.magpie.offline

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import ca.bunker41.magpie.MagpieApplication
import java.util.concurrent.TimeUnit

/**
 * Background replay via WorkManager, so pending operations are delivered even when the app
 * (and its web view) is closed or was killed:
 *  - a unique one-time job with a CONNECTED network constraint, enqueued whenever something is
 *    queued — it runs as soon as the device is online, with exponential retry backoff;
 *  - a unique hourly periodic job (same constraint) as a safety net while the queue is non-empty.
 */
class ReplayScheduler(context: Context) {
    private val appContext = context.applicationContext
    private val workManager by lazy { WorkManager.getInstance(appContext) }

    private val constraints = Constraints.Builder()
        .setRequiredNetworkType(NetworkType.CONNECTED)
        .build()

    fun enqueueOneTime(replace: Boolean) {
        val request = OneTimeWorkRequestBuilder<ReplayWorker>()
            .setConstraints(constraints)
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
            .addTag(TAG)
            .build()
        workManager.enqueueUniqueWork(ONE_TIME, if (replace) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP, request)
    }

    fun ensurePeriodic() {
        val request = PeriodicWorkRequestBuilder<ReplayWorker>(1, TimeUnit.HOURS)
            .setConstraints(constraints)
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
            .addTag(TAG)
            .build()
        workManager.enqueueUniquePeriodicWork(PERIODIC, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    fun cancelPeriodic() {
        workManager.cancelUniqueWork(PERIODIC)
    }

    fun cancelAll() {
        workManager.cancelUniqueWork(ONE_TIME)
        workManager.cancelUniqueWork(PERIODIC)
    }

    companion object {
        const val TAG = "magpie-offline-replay"
        const val ONE_TIME = "magpie-offline-replay"
        const val PERIODIC = "magpie-offline-replay-periodic"
    }
}

/** WorkManager entry point. WorkManager applies the backoff, so the engine's own backoff is bypassed. */
class ReplayWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val sync = MagpieApplication.from(applicationContext).offlineSync
        return when (sync.replayNow(ignoreBackoff = true)) {
            is ReplayResult.RetryLater -> Result.retry()
            // Nothing to do, finished, not configured, or sign-in required (a new `configure`
            // re-enqueues the job): stop here.
            else -> Result.success()
        }
    }
}
