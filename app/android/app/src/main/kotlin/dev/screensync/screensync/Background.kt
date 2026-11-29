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
        prefs(context).getString("text", null) ?: "Ready to receive"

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
 * a transfer doesn't stall when the screen is off.
 */
object Awake {
    private var cpu: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null

    @Suppress("DEPRECATION")
    fun hold(context: Context, on: Boolean) {
        try {
            if (on) {
                if (cpu == null) {
                    val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                    cpu = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "FileSyncer:transfer")
                        .apply { setReferenceCounted(false) }
                    val manager = context.applicationContext
                        .getSystemService(Context.WIFI_SERVICE) as WifiManager
                    wifi = manager.createWifiLock(
                        WifiManager.WIFI_MODE_FULL_HIGH_PERF,
                        "FileSyncer:transfer",
                    ).apply { setReferenceCounted(false) }
                }
                // However long a transfer takes, nothing is held for ever.
                cpu?.acquire(60 * 60 * 1000L)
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
