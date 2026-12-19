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
 * Keeps the app, and with it the receiving or an open link, running while
 * its screen is closed. Android requires the permanent notification that
 * goes with it.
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
        // Only receiving begins again by itself after Android ended the
        // app: a link ended with it.
        return if (Background.on(this)) START_STICKY else START_NOT_STICKY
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

        /**
         * Brings the service to what the app last said: it runs while
         * there is something to run for, with the words of now. [start]s
         * it only when it is [wanted][Background.wanted] for something
         * new; a change of words alone needs no start, which Android
         * refuses while the app is off the screen.
         */
        fun update(context: Context, start: Boolean) {
            when {
                !Background.wanted(context) ->
                    context.stopService(Intent(context, ReceiveService::class.java))
                start -> start(context)
                else -> Notices.refreshListening(context)
            }
        }
    }
}
