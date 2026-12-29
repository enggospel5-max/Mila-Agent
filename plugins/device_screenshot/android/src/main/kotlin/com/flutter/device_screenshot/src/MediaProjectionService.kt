package com.flutter.device_screenshot.src

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat

/**
 * Android-only foreground-service boundary for a user-approved screen session.
 * The app starts this service only after the user has accepted the consent UI.
 */
class MediaProjectionService : Service() {
    companion object {
        const val NOTIFICATION_CHANNEL_ID = "mila_screen_access"
        const val ACTION_START_SERVICE = "com.mila.agent.START_SCREEN_ACCESS"
        const val ACTION_STOP_SERVICE = "com.mila.agent.STOP_SCREEN_ACCESS"
        const val EXTRA_RESULT_CODE = "mila_projection_result_code"
        const val EXTRA_RESULT_DATA = "mila_projection_result_data"
        const val NOTIFICATION_ID = 7051
    }

    private var projection: MediaProjection? = null
    private var projectionCallback: MediaProjection.Callback? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP_SERVICE -> {
                stopProjection()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf(startId)
                return START_NOT_STICKY
            }
            ACTION_START_SERVICE -> {
                try {
                    enterForeground()
                    obtainProjection(intent)
                } catch (error: Exception) {
                    MediaProjectionSession.notifyError(
                        error.message ?: "Android could not start screen access."
                    )
                    stopProjection()
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf(startId)
                    return START_NOT_STICKY
                }
            }
            else -> {
                stopSelf(startId)
                return START_NOT_STICKY
            }
        }
        return START_NOT_STICKY
    }

    private fun enterForeground() {
        val notification = NotificationCompat.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setContentTitle("Mila Agent")
            .setContentText("Screen access is active")
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun obtainProjection(intent: Intent) {
        val resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, 0)
        val resultData = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            (intent.getParcelableExtra(EXTRA_RESULT_DATA) as? Intent)
        }
        if (resultData == null) {
            throw IllegalStateException("Android did not return the screen-access grant.")
        }

        val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE)
            as? MediaProjectionManager
            ?: throw IllegalStateException("Screen capture is unavailable on this device.")
        val grantedProjection = manager.getMediaProjection(resultCode, resultData)
            ?: throw IllegalStateException("Android did not provide screen access.")

        projection = grantedProjection
        val callback = object : MediaProjection.Callback() {
            override fun onStop() {
                projection = null
                projectionCallback = null
                MediaProjectionSession.clearProjection(grantedProjection)
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
        projectionCallback = callback
        grantedProjection.registerCallback(callback, Handler(Looper.getMainLooper()))
        MediaProjectionSession.setProjection(grantedProjection)
        MediaProjectionSession.notifyReady(grantedProjection)
    }

    private fun stopProjection() {
        val active = projection
        val callback = projectionCallback
        projection = null
        projectionCallback = null
        if (active != null) {
            if (callback != null) {
                try {
                    active.unregisterCallback(callback)
                } catch (_: Exception) {
                }
            }
            MediaProjectionSession.clearProjection(active)
            try {
                active.stop()
            } catch (_: Exception) {
            }
        }
    }

    override fun onDestroy() {
        stopProjection()
        super.onDestroy()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL_ID,
            "Screen access",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Shown while Mila is using screen recognition."
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.createNotificationChannel(channel)
    }
}

/** In-process handoff from the foreground service to the Flutter plugin. */
internal object MediaProjectionSession {
    @Volatile
    var projection: MediaProjection? = null
        private set

    @Volatile
    var onReady: ((MediaProjection) -> Unit)? = null

    @Volatile
    var onError: ((String) -> Unit)? = null

    fun setProjection(value: MediaProjection) {
        projection = value
    }

    fun clearProjection(value: MediaProjection? = null) {
        if (value == null || projection === value) projection = null
    }

    fun notifyReady(value: MediaProjection) {
        onReady?.invoke(value)
    }

    fun notifyError(message: String) {
        onError?.invoke(message)
    }
}
