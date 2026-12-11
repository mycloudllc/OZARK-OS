package com.ozarkmountain.ozark_remote

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

// Keeps Ozark Remote running with its screen closed (Settings > Phone >
// Stay connected), so the link to the radio stays up while driving and the
// phone's notifications and calls reach it. Android requires the small
// "Connected to the radio" notification for that.
class RadioService : Service() {
    companion object {
        private const val CHANNEL = "connection"
        private const val ID = 1
        @Volatile var running = false
            private set
    }

    override fun onCreate() {
        super.onCreate()
        running = true
        Engine.get(this)  // the app's Dart side, with the link to the radio
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = notification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // The location type only with Location allowed (Android 14 refuses it
            // otherwise): the heading for the radio's compass, with the app closed
            var type = ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            if (PhoneBridge.headingOn()) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            startForeground(ID, notification, type)
        } else {
            startForeground(ID, notification)
        }
        // Started again by Android if it has to stop it
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    @Suppress("DEPRECATION")
    private fun notification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Connection to the radio", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Shown while Ozark Remote stays connected in the background"
                    setShowBadge(false)
                }
            )
            Notification.Builder(this, CHANNEL)
        } else {
            Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
        )
        val radio = PhoneBridge.radioName()
        return builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(if (radio.isNotEmpty()) "Connected to $radio" else "Connected to the radio")
            .setContentText(if (PhoneBridge.headingOn()) "Sending notifications, calls and heading to the radio"
                            else "Sending notifications and calls to the radio")
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }
}
