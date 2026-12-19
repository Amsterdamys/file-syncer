package dev.screensync.screensync

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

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

    /** The permanent notification is up: it gets the words of now. */
    fun refreshListening(context: Context) {
        try {
            if (manager(context).activeNotifications.none { it.id == LISTENING }) return
            manager(context).notify(LISTENING, listening(context))
        } catch (e: Exception) {
            // It says what it said.
        }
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
     * With [copy] it has that one button, which copies the text that
     * arrived without opening the app.
     *
     * With [hidden], [text] is somebody's words (the beginning of a text
     * that arrived). They are shown only while the phone is unlocked and
     * in use. While it is locked or its screen is off, [hidden] stands in
     * their place, and the words come when the user unlocks the phone:
     * a phone left on a table must not show them to whoever picks it up.
     */
    fun show(
        context: Context,
        id: String,
        title: String,
        text: String,
        save: String?,
        decline: String?,
        copy: String?,
        hidden: String?,
    ) {
        val number = number(id) ?: return
        if (hidden != null) {
            guarded = Guarded(number, title, text, copy, hidden)
            watchLock(context)
        } else if (guarded?.number == number) {
            guarded = null
        }
        val covered = hidden != null && away(context)
        post(context, number, title, text, save, decline, copy, hidden, covered, quiet = false)
    }

    /**
     * Puts a notification up; a [covered] one with [hidden] in place of
     * its words. A [quiet] one only changes what is already there: no
     * sound and no banner a second time.
     */
    private fun post(
        context: Context,
        number: Int,
        title: String,
        text: String,
        save: String?,
        decline: String?,
        copy: String?,
        hidden: String?,
        covered: Boolean,
        quiet: Boolean,
    ) {
        channels(context)
        val words = if (hidden != null && covered) hidden else text
        guarded?.takeIf { it.number == number }?.covered = covered
        val builder = NotificationCompat.Builder(context, CHANNEL_EVENTS)
            .setSmallIcon(R.drawable.ic_notice)
            .setContentIntent(open(context))
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setOnlyAlertOnce(quiet)
        if (words.isNotEmpty()) {
            builder.setContentTitle(title).setContentText(words)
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
        if (copy != null) {
            builder.addAction(0, copy, copyTap(context))
            if (words.isNotEmpty()) {
                // As much of it as the notification has room for when it
                // is pulled open, not one line.
                builder.setStyle(NotificationCompat.BigTextStyle().bigText(words))
            }
        }
        if (hidden != null) {
            // For a phone that is set to hide what notifications say on
            // its lock screen: Android then shows this in place of ours.
            builder.setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            builder.setPublicVersion(
                NotificationCompat.Builder(context, CHANNEL_EVENTS)
                    .setSmallIcon(R.drawable.ic_notice)
                    .setContentTitle(title)
                    .setContentText(hidden)
                    .build(),
            )
        }
        try {
            manager(context).notify(number, builder.build())
        } catch (e: SecurityException) {
            // Notifications are off; the app shows it when it is opened.
        }
    }

    /** A notification with somebody's words in it, as the app asked for it. */
    private class Guarded(
        val number: Int,
        val title: String,
        val text: String,
        val copy: String?,
        val hidden: String,
    ) {
        /** Whether it is up without its words right now. */
        var covered = false
    }

    /** The notification with words that is up now, if any. */
    private var guarded: Guarded? = null

    private var watching = false

    /** Whether the phone is out of its owner's hands: locked, or its screen off. */
    private fun away(context: Context): Boolean {
        val keyguard = context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        return keyguard.isKeyguardLocked || !power.isInteractive
    }

    /**
     * Hears the screen go off and the phone being unlocked, to take the
     * words off the notification and to put them back. Once, for as long
     * as the app runs: it costs nothing while no such notification is up.
     */
    private fun watchLock(context: Context) {
        if (watching) return
        watching = true
        val moments = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        ContextCompat.registerReceiver(
            context.applicationContext,
            object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    // "The user is present" is itself the word that the
                    // phone was unlocked; the phone isn't asked again.
                    val unlocked = intent.action == Intent.ACTION_USER_PRESENT
                    refresh(context, covered = !unlocked && away(context))
                }
            },
            moments,
            // "Exported", or the unlocking is never heard: that word comes
            // from Android's lock screen, which is another app to Android,
            // and a receiver that is not exported hears only the system
            // itself (seen on Android 15: the screen going on arrived, the
            // unlocking did not). Nothing else can reach it: all three are
            // words that only Android may say.
            ContextCompat.RECEIVER_EXPORTED,
        )
    }

    /** Shows the words or covers them, when that has changed since last time. */
    private fun refresh(context: Context, covered: Boolean) {
        val notice = guarded ?: return
        if (notice.covered == covered) return
        // Swiped away by the user meanwhile: it stays away.
        if (manager(context).activeNotifications.none { it.id == notice.number }) {
            guarded = null
            return
        }
        post(
            context,
            notice.number,
            notice.title,
            notice.text,
            null,
            null,
            notice.copy,
            notice.hidden,
            covered,
            quiet = true,
        )
    }

    fun cancel(context: Context, id: String) {
        val number = number(id) ?: return
        if (guarded?.number == number) guarded = null
        manager(context).cancel(number)
    }

    private fun answer(context: Context, save: Boolean): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            if (save) 1 else 2,
            Intent(context, NoticeReceiver::class.java).putExtra("save", save),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    /**
     * What Copy does. It carries no text: the app, which holds the text,
     * is told of the tap and copies it. A broadcast and not the screen,
     * so that the user stays in the app they are working in.
     */
    private fun copyTap(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            3,
            Intent(context, CopyReceiver::class.java),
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

/** Copy of a text's notification was tapped. */
class CopyReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Notices.cancel(context, "text")
        Engine.copyTapped()
    }
}
