package com.example.magpie.offline

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.example.magpie.R
import com.example.magpie.main.MainActivity

/**
 * System notification for offline changes the server didn't apply (conflict/rejected), used
 * when the app is in the background. In the foreground the activity shows a banner instead.
 * Posts only if the person has allowed notifications (Android 13+ runtime permission).
 */
class AttentionNotifier(context: Context) {
    private val appContext = context.applicationContext

    fun createChannel() {
        val channel = NotificationChannel(
            CHANNEL_ID,
            appContext.getString(R.string.notification_channel_sync),
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply { description = appContext.getString(R.string.notification_channel_sync_description) }
        appContext.getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }

    fun notifyAttention(count: Int) {
        if (count <= 0 || !canPost()) return
        val intent = Intent(appContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(appContext, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val text = appContext.resources.getQuantityString(R.plurals.offline_attention, count, count)
        val notification = NotificationCompat.Builder(appContext, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(appContext.getString(R.string.offline_attention_dialog_title))
            .setContentText(text)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setColor(ContextCompat.getColor(appContext, R.color.brand_teal))
            .build()
        try {
            NotificationManagerCompat.from(appContext).notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Permission revoked between the check and the call.
        }
    }

    fun cancel() {
        NotificationManagerCompat.from(appContext).cancel(NOTIFICATION_ID)
    }

    private fun canPost(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(appContext, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        return NotificationManagerCompat.from(appContext).areNotificationsEnabled()
    }

    private companion object {
        const val CHANNEL_ID = "offline-sync"
        const val NOTIFICATION_ID = 4101
    }
}
