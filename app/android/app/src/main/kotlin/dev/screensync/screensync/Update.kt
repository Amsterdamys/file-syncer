package dev.screensync.screensync

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hands a newer version of the app to Android. The app has downloaded the
 * file and checked that it is the published one; Android checks for itself
 * that it is signed with the same key as the app that is installed.
 *
 * Android asks the user whether to update; the first time it also sends
 * them to the switch that lets this app install apps. Where Android lets
 * an app update itself without asking (12 and newer, if it wants to), it
 * does. Either way the app is closed while it is replaced.
 */
object Update {
    private val main = Handler(Looper.getMainLooper())

    /** Answers `true` once Android has the file, `false` when it could not take it. */
    fun install(context: Context, path: String?, result: MethodChannel.Result) {
        val file = path?.let { File(it) }
        if (file == null || !file.isFile) {
            result.success(false)
            return
        }
        // The file is as big as the app: not copied on the thread that draws.
        Thread {
            val ok = try {
                commit(context.applicationContext, file)
                true
            } catch (e: Exception) {
                false
            }
            main.post { result.success(ok) }
        }.start()
    }

    private fun commit(context: Context, file: File) {
        val installer = context.packageManager.packageInstaller
        // What an earlier try left with Android, never answered.
        for (old in installer.mySessions) {
            try {
                installer.abandonSession(old.sessionId)
            } catch (e: Exception) {
                // Android clears it away in time.
            }
        }
        val params = PackageInstaller.SessionParams(
            PackageInstaller.SessionParams.MODE_FULL_INSTALL,
        )
        params.setAppPackageName(context.packageName)
        params.setSize(file.length())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setRequireUserAction(
                PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED,
            )
        }
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { session ->
                session.openWrite("update.apk", 0, file.length()).use { out ->
                    file.inputStream().use { it.copyTo(out) }
                    session.fsync(out)
                }
                // Android fills in how it went, so it must be able to change it.
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        PendingIntent.FLAG_MUTABLE
                    } else {
                        0
                    }
                val status = PendingIntent.getBroadcast(
                    context,
                    id,
                    Intent(context, UpdateReceiver::class.java),
                    flags,
                )
                session.commit(status.intentSender)
            }
        } catch (e: Exception) {
            try {
                installer.abandonSession(id)
            } catch (again: Exception) {
                // It was never there, or is gone already.
            }
            throw e
        }
    }
}

/** Hears from Android how the update it was handed is going. */
class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            // Android wants to ask the user: its question is shown.
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val question = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                if (question == null) {
                    Engine.updateEnded(false)
                    return
                }
                try {
                    val screen = Engine.activity
                    if (screen != null) {
                        screen.startActivity(question)
                    } else {
                        context.startActivity(question.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    }
                } catch (e: Exception) {
                    Engine.updateEnded(false)
                }
            }
            // The app was replaced: this copy of it is gone, or about to be.
            PackageInstaller.STATUS_SUCCESS -> Unit
            // The user said no to Android's question.
            PackageInstaller.STATUS_FAILURE_ABORTED -> Engine.updateEnded(true)
            else -> Engine.updateEnded(false)
        }
    }
}
