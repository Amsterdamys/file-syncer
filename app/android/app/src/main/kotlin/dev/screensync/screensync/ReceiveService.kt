package dev.screensync.screensync

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Keeps the app, and with it the receiving, running while its screen is
 * closed. Android requires the permanent notification that goes with it.
 */
class ReceiveService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        if (!showNotification()) return
        // After a restart of the phone nothing else has started the app yet.
        Engine.get(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Again on every start: the words may be in another language now.
        showNotification()
        return START_STICKY
    }

    private fun showNotification(): Boolean = try {
        ServiceCompat.startForeground(
            this,
            Notices.LISTENING,
            Notices.listening(this),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            } else {
                0
            },
        )
        true
    } catch (e: Exception) {
        // The system doesn't allow it right now; the app receives while open.
        stopSelf()
        false
    }

    companion object {
        fun start(context: Context) {
            ContextCompat.startForegroundService(
                context,
                Intent(context, ReceiveService::class.java),
            )
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, ReceiveService::class.java))
        }
    }
}
