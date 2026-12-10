package com.trackly.trackly

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Keeps Trackly's process awake while Google Sign-In is open in the browser.
 *
 * Sign-in hands the login code back to a small web server inside Trackly
 * (http://127.0.0.1:<port>/callback). Some phones (Samsung especially) freeze
 * background apps a few seconds after the browser opens, so that server could
 * not answer and sign-in hung. A short foreground service marks Trackly as
 * active, so Android doesn't freeze it. It stops as soon as sign-in finishes,
 * and Android ends it automatically after ~3 minutes at most.
 */
class SignInKeepAliveService : Service() {

    companion object {
        private const val CHANNEL_ID = "trackly_signin"
        private const val NOTIFICATION_ID = 4711

        fun start(context: Context) {
            val intent = Intent(context, SignInKeepAliveService::class.java)
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, SignInKeepAliveService::class.java))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureChannel()
        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_trackly)
            .setContentTitle("Signing in to Google")
            .setContentText("Finish in the browser, then return to Trackly.")
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()
        val type = if (Build.VERSION.SDK_INT >= 34) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE
        } else {
            0
        }
        try {
            ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, type)
        } catch (_: Exception) {
            // If Android refuses (e.g. app already in background), sign-in
            // still proceeds exactly as before.
            stopSelf()
        }
        return START_NOT_STICKY
    }

    // Called by Android 14+ when the short-service time limit is reached.
    override fun onTimeout(startId: Int) {
        stopSelf()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL_ID,
                        "Google Sign-In",
                        NotificationManager.IMPORTANCE_LOW,
                    ).apply {
                        description = "Shown briefly while you sign in to Google."
                    },
                )
            }
        }
    }
}
