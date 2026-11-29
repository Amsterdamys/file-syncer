package dev.screensync.screensync

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

/** The app's notifications: the permanent one, and what arrives or is asked. */
object Notices {
    const val LISTENING = 1
    private const val ASK = 2
    private const val TEXT = 3
    private const val RECEIVED = 4

    private const val CHANNEL_LISTENING = "listening"
    private const val CHANNEL_EVENTS = "events"

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** Makes the two kinds of notification known, under their current names. */
    private fun channels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        manager(context).createNotificationChannel(
            NotificationChannel(
                CHANNEL_LISTENING,
                Background.listening(context),
                NotificationManager.IMPORTANCE_LOW,
            ).apply { setShowBadge(false) },
        )
        manager(context).createNotificationChannel(
            NotificationChannel(
                CHANNEL_EVENTS,
                Background.events(context),
                NotificationManager.IMPORTANCE_HIGH,
            ),
        )
    }

    /** Opens the app, on whatever it is showing. */
    private fun open(context: Context): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    /** The permanent notification of [ReceiveService]. */
    fun listening(context: Context): Notification {
        channels(context)
        return NotificationCompat.Builder(context, CHANNEL_LISTENING)
            .setSmallIcon(R.drawable.ic_notice)
            .setContentTitle("File Syncer")
            .setContentText(Background.text(context))
            .setContentIntent(open(context))
            .setOngoing(true)
            // A group of its own, so the system doesn't fold it in with
            // what arrived.
            .setGroup("permanent")
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun number(id: String): Int? = when (id) {
        "ask" -> ASK
        "text" -> TEXT
        "received" -> RECEIVED
        else -> null
    }

    /**
     * Shows that something arrived or is asked. With [save] and [decline]
     * the notification has these two buttons, which answer the question.
     */
    fun show(
        context: Context,
        id: String,
        title: String,
        text: String,
        save: String?,
        decline: String?,
    ) {
        val number = number(id) ?: return
        channels(context)
        val builder = NotificationCompat.Builder(context, CHANNEL_EVENTS)
            .setSmallIcon(R.drawable.ic_notice)
            .setContentIntent(open(context))
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
        if (text.isNotEmpty()) {
            builder.setContentTitle(title).setContentText(text)
        } else {
            // One sentence and nothing else: shown whole, on as many lines
            // as it needs, which a title isn't.
            builder.setContentText(title)
                .setStyle(NotificationCompat.BigTextStyle().bigText(title))
        }
        if (save != null && decline != null) {
            builder.addAction(0, decline, answer(context, false))
            builder.addAction(0, save, answer(context, true))
            // A question nobody answers ends on the other device; if the
            // app can't take this down then, it goes by itself.
            builder.setTimeoutAfter(2 * 60 * 1000L)
        }
        try {
            manager(context).notify(number, builder.build())
        } catch (e: SecurityException) {
            // Notifications are off; the app shows it when it is opened.
        }
    }

    fun cancel(context: Context, id: String) {
        manager(context).cancel(number(id) ?: return)
    }

    private fun answer(context: Context, save: Boolean): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            if (save) 1 else 2,
            Intent(context, NoticeReceiver::class.java).putExtra("save", save),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
}

/** A button of the question's notification was tapped. */
class NoticeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Notices.cancel(context, "ask")
        Engine.answer(intent.getBooleanExtra("save", false))
    }
}
