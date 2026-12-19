package dev.screensync.screensync

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import android.os.PowerManager

/**
 * What the app last said about receiving in the background: whether to,
 * and the words to show, in the language the app is in. Kept here so the
 * service can start without the app, after the phone was restarted.
 */
object Background {
    /**
     * What the permanent notification says while files are shared by link;
     * `null` while they are not. Only for as long as the app runs: a link
     * ends with it, so it is never written down.
     */
    @Volatile
    var sharing: String? = null

    /** Whether the service has anything to run for. */
    fun wanted(context: Context): Boolean = on(context) || sharing != null

    private fun prefs(context: Context) =
        context.getSharedPreferences("background", Context.MODE_PRIVATE)

    fun save(context: Context, on: Boolean, text: String?, listening: String?, events: String?) {
        prefs(context).edit()
            .putBoolean("on", on)
            .putString("text", text)
            .putString("listening", listening)
            .putString("events", events)
            .apply()
    }

    fun on(context: Context): Boolean = prefs(context).getBoolean("on", false)

    fun text(context: Context): String =
        sharing ?: prefs(context).getString("text", null) ?: "Ready to receive"

    fun listening(context: Context): String =
        prefs(context).getString("listening", null) ?: "Ready to receive (permanent)"

    fun events(context: Context): String =
        prefs(context).getString("events", null) ?: "Files, texts and questions"
}

/** Starts receiving again after the phone was restarted or the app updated. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            return
        }
        if (!Background.on(context)) return
        try {
            ReceiveService.start(context)
        } catch (e: Exception) {
            // Not allowed right now: receiving starts when the app is opened.
        }
    }
}

/**
 * Keeps the processor and the Wi-Fi going while files are on their way, so
 * a transfer doesn't stall when the screen is off, and while a link is
 * open, so that somebody's browser gets an answer.
 */
object Awake {
    private val transfer = Lock("FileSyncer:transfer", 60)

    /** An hour, and at most one more for what is on its way at its end. */
    private val link = Lock("FileSyncer:link", 125)

    fun hold(context: Context, on: Boolean) = transfer.set(context, on)

    fun share(context: Context, on: Boolean) = link.set(context, on)

    /** Held for [minutes] at the most: nothing is held for ever. */
    private class Lock(private val name: String, private val minutes: Long) {
        private var cpu: PowerManager.WakeLock? = null
        private var wifi: WifiManager.WifiLock? = null

        @Suppress("DEPRECATION")
        fun set(context: Context, on: Boolean) {
            try {
                if (on) {
                    if (cpu == null) {
                        val power =
                            context.getSystemService(Context.POWER_SERVICE) as PowerManager
                        cpu = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, name)
                            .apply { setReferenceCounted(false) }
                        val manager = context.applicationContext
                            .getSystemService(Context.WIFI_SERVICE) as WifiManager
                        wifi = manager.createWifiLock(
                            WifiManager.WIFI_MODE_FULL_HIGH_PERF,
                            name,
                        ).apply { setReferenceCounted(false) }
                    }
                    cpu?.acquire(minutes * 60 * 1000L)
                    wifi?.acquire()
                } else {
                    cpu?.let { if (it.isHeld) it.release() }
                    wifi?.let { if (it.isHeld) it.release() }
                }
            } catch (e: Exception) {
                // Without it a transfer may be slower with the screen off.
            }
        }
    }
}
