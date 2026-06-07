package com.nxg.openclawproot

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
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

    private var nineRouterProcess: Process? = null
    private var nineRouterThread: Thread? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private val lock = Object()
    @Volatile private var stopping = false
    private var processStartTime: Long = 0
    private var restartCount = 0
    private val maxRestarts = 5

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
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(NOTIFICATION_ID, buildNotification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
                android.util.Log.i("NineRouterService", "9Router Foreground Service started with specialUse type")
            } else {
                startForeground(NOTIFICATION_ID, buildNotification())
                android.util.Log.i("NineRouterService", "9Router Foreground Service started")
            }
        } catch (e: Exception) {
            android.util.Log.e("NineRouterService", "startForeground failed: ${e.message}", e)
        }

        stopping = false
        acquireWakeLock()
        startNineRouter()
        
        handler.removeCallbacks(healthCheckRunnable)
        handler.postDelayed(healthCheckRunnable, HEALTH_CHECK_INTERVAL_MS)
        return START_STICKY
    }

    override fun onDestroy() {
        isProxyHealthy = false
        handler.removeCallbacks(healthCheckRunnable)
        stopNineRouter()
        releaseWakeLock()
        super.onDestroy()
    }

    private fun startNineRouter() {
        synchronized(lock) {
            if (stopping) return
            if (nineRouterProcess?.isAlive == true) return
            processStartTime = System.currentTimeMillis()
        }

        nineRouterThread = Thread {
            try {
                val filesDir = applicationContext.filesDir.absolutePath
                val nativeLibDir = applicationContext.applicationInfo.nativeLibraryDir
                val pm = ProcessManager(filesDir, nativeLibDir)

                // Ensure 9router log directory exists inside proot tmp
                val logFile = File(filesDir, "rootfs/ubuntu/tmp/9router.log")
                logFile.parentFile?.mkdirs()
                if (logFile.exists()) {
                    logFile.writeText("") // Clear logs on start
                } else {
                    logFile.createNewFile()
                }

                android.util.Log.i("NineRouterService", "Spawning native 9router process inside proot...")
                synchronized(lock) {
                    if (stopping) return@Thread
                    nineRouterProcess = pm.startProotProcess("9router --port 20128 --no-browser --skip-update --tray")
                }
                android.util.Log.i("NineRouterService", "9router process spawned")

                // Read stdout and stderr and redirect them to /tmp/9router.log
                val proc = nineRouterProcess!!
                val logWriter = logFile.bufferedWriter()

                val stdoutThread = Thread {
                    try {
                        val reader = BufferedReader(InputStreamReader(proc.inputStream))
                        var line: String?
                        while (reader.readLine().also { line = it } != null) {
                            val l = line ?: continue
                            synchronized(logFile) {
                                logWriter.write(l + "\n")
                                logWriter.flush()
                            }
                            android.util.Log.d("9Router-Out", l)
                        }
                    } catch (_: Exception) {}
                }

                val stderrThread = Thread {
                    try {
                        val reader = BufferedReader(InputStreamReader(proc.errorStream))
                        var line: String?
                        while (reader.readLine().also { line = it } != null) {
                            val l = line ?: continue
                            synchronized(logFile) {
                                logWriter.write("[ERR] " + l + "\n")
                                logWriter.flush()
                            }
                            android.util.Log.e("9Router-Err", l)
                        }
                    } catch (_: Exception) {}
                }

                stdoutThread.start()
                stderrThread.start()

                val exitCode = proc.waitFor()
                logWriter.close()
                val uptimeMs = System.currentTimeMillis() - processStartTime
                val uptimeSec = uptimeMs / 1000
                android.util.Log.i("NineRouterService", "9router exited with code $exitCode (uptime: ${uptimeSec}s)")

                if (stopping) return@Thread

                if (uptimeMs > 60_000) {
                    restartCount = 0
                }

                if (restartCount < maxRestarts) {
                    restartCount++
                    val delayMs = minOf(2000L * (1 shl (restartCount - 1)), 16000L)
                    android.util.Log.i("NineRouterService", "Auto-restarting 9router in ${delayMs / 1000}s (attempt $restartCount/$maxRestarts)...")
                    Thread.sleep(delayMs)
                    if (!stopping) {
                        startNineRouter()
                    }
                } else {
                    android.util.Log.w("NineRouterService", "Max restarts reached. 9router stopped.")
                }
            } catch (e: Exception) {
                if (!stopping) {
                    android.util.Log.e("NineRouterService", "9router error: ${e.message}", e)
                }
            }
        }.also { it.start() }
    }

    private fun stopNineRouter() {
        val procToStop: Process?
        synchronized(lock) {
            stopping = true
            restartCount = maxRestarts
            nineRouterThread?.run {
                interrupt()
            }
            nineRouterThread = null
            procToStop = nineRouterProcess
            nineRouterProcess = null
        }
        android.util.Log.i("NineRouterService", "Stopping 9router natively...")
        procToStop?.let { proc ->
            Thread({
                try {
                    proc.destroy() // SIGTERM
                    if (!proc.waitFor(3, java.util.concurrent.TimeUnit.SECONDS)) {
                        proc.destroyForcibly()
                    }
                } catch (_: Exception) {
                    try { proc.destroyForcibly() } catch (_: Exception) {}
                }
            }, "9router-stop").apply { isDaemon = true }.start()
        }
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
