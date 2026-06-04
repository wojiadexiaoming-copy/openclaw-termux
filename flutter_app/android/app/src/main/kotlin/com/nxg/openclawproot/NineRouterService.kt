package com.nxg.openclawproot

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import java.net.HttpURLConnection
import java.net.URL

class NineRouterService : Service() {
    companion object {
        const val NOTIFICATION_ID = 7
        const val NINE_ROUTER_PORT = 20128
        // Wakelock renewed every 10 minutes instead of a fixed 24-hour hold
        private const val WAKELOCK_DURATION_MS = 10 * 60 * 1000L
        private const val HEALTH_CHECK_INTERVAL_MS = 30 * 1000L

        /** True only when the 9router HTTP endpoint is actually responsive. */
        var isProxyHealthy = false
            private set

        fun start(context: Context) {
            val intent = Intent(context, NineRouterService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, NineRouterService::class.java)
            context.stopService(intent)
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private val healthCheckRunnable = object : Runnable {
        override fun run() {
            renewWakeLock()
            checkProxyHealth()
            handler.postDelayed(this, HEALTH_CHECK_INTERVAL_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, buildNotification())
        acquireWakeLock()
        handler.removeCallbacks(healthCheckRunnable)
        handler.postDelayed(healthCheckRunnable, HEALTH_CHECK_INTERVAL_MS)
        return START_STICKY
    }

    override fun onDestroy() {
        isProxyHealthy = false
        handler.removeCallbacks(healthCheckRunnable)
        releaseWakeLock()
        super.onDestroy()
    }

    /** Check whether the 9router daemon is actually responding on its port. */
    private fun checkProxyHealth() {
        Thread {
            isProxyHealthy = try {
                val conn = URL("http://127.0.0.1:$NINE_ROUTER_PORT/").openConnection() as HttpURLConnection
                conn.connectTimeout = 3000
                conn.readTimeout = 3000
                conn.requestMethod = "GET"
                val code = conn.responseCode
                conn.disconnect()
                code in 200..499
            } catch (_: Exception) {
                false
            }
        }.start()
    }

    private fun acquireWakeLock() {
        releaseWakeLock()
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "OpenClaw::NineRouterWakeLock"
        )
        wakeLock?.acquire(WAKELOCK_DURATION_MS)
    }

    private fun renewWakeLock() {
        if (wakeLock?.isHeld == true) return
        acquireWakeLock()
    }

    private fun releaseWakeLock() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                GatewayService.CHANNEL_ID,
                "OpenClaw Gateway",
                NotificationManager.IMPORTANCE_LOW
            )
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val intent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, GatewayService.CHANNEL_ID)
                .setContentTitle("9Router")
                .setContentText("9Router is running on port 20128")
                .setSmallIcon(android.R.drawable.ic_menu_manage)
                .setContentIntent(pendingIntent)
                .setOngoing(true)
                .build()
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
                .setContentTitle("9Router")
                .setContentText("9Router is running on port 20128")
                .setSmallIcon(android.R.drawable.ic_menu_manage)
                .setContentIntent(pendingIntent)
                .setOngoing(true)
                .build()
        }
    }
}
