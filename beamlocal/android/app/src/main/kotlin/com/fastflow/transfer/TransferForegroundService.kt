package com.fastflow.transfer

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

/**
 * Keeps a transfer alive while the app is in the background and shows its
 * notification. It is started (and updated) by [FastFlowNearby] with
 * ContextCompat.startForegroundService, and stopped with Context.stopService.
 *
 * It does no transfer work itself: its only job is to tell Android that the
 * app is doing something the user asked for, so the process is not killed.
 */
class TransferForegroundService : Service() {
    companion object {
        private const val CHANNEL_ID = "fastflow_transfers"
        private const val NOTIFICATION_ID = 4101

        const val EXTRA_TITLE = "title"
        const val EXTRA_TEXT = "text"

        /** 0..100, or -1 for no progress bar. */
        const val EXTRA_PROGRESS = "progress"
        const val EXTRA_SENDING = "sending"
        const val EXTRA_CHANNEL_NAME = "channelName"
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = buildNotification(intent)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        // If Android ever kills the process, do not bring the service back
        // with no transfer behind it.
        return START_NOT_STICKY
    }

    private fun buildNotification(intent: Intent?): Notification {
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "BeamLocal"
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: ""
        val progress = intent?.getIntExtra(EXTRA_PROGRESS, -1) ?: -1
        val sending = intent?.getBooleanExtra(EXTRA_SENDING, true) ?: true
        val channelName = intent?.getStringExtra(EXTRA_CHANNEL_NAME) ?: "Transfers"
        createChannel(channelName)

        val openApp = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(
                if (sending) android.R.drawable.stat_sys_upload
                else android.R.drawable.stat_sys_download,
            )
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(openApp)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        if (progress in 0..100) {
            builder.setProgress(100, progress, false)
        }
        return builder.build()
    }

    private fun createChannel(name: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, name, NotificationManager.IMPORTANCE_LOW),
        )
    }
}
