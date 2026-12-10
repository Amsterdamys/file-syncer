package local.tools.wirelessdebugtile

import android.content.ContentResolver
import android.provider.Settings

object WirelessDebugSetting {
    const val KEY = "adb_wifi_enabled"

    fun isOn(resolver: ContentResolver): Boolean =
        Settings.Global.getInt(resolver, KEY, 0) == 1

    /** Returns false when the permission is missing. */
    fun set(resolver: ContentResolver, on: Boolean): Boolean =
        try {
            Settings.Global.putInt(resolver, KEY, if (on) 1 else 0)
        } catch (e: SecurityException) {
            false
        }
}
