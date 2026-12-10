package local.tools.wirelessdebugtile

import android.database.ContentObserver
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

class WirelessDebugTileService : TileService() {
    private var observer: ContentObserver? = null
    private var denied = false

    override fun onStartListening() {
        // Asked again each time the panel opens, so a permission granted
        // after a refused tap brings the tile back.
        denied = checkSelfPermission(android.Manifest.permission.WRITE_SECURE_SETTINGS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED
        refresh()
        val o = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) = refresh()
        }
        observer = o
        contentResolver.registerContentObserver(
            Settings.Global.getUriFor(WirelessDebugSetting.KEY), false, o
        )
    }

    override fun onStopListening() {
        observer?.let { contentResolver.unregisterContentObserver(it) }
        observer = null
    }

    override fun onClick() {
        if (isLocked) unlockAndRun { toggle() } else toggle()
    }

    private fun toggle() {
        val ok = WirelessDebugSetting.set(contentResolver, !WirelessDebugSetting.isOn(contentResolver))
        denied = !ok
        refresh()
    }

    private fun refresh() {
        val tile = qsTile ?: return
        if (denied) {
            tile.state = Tile.STATE_UNAVAILABLE
            if (Build.VERSION.SDK_INT >= 29) tile.subtitle = "Needs permission"
        } else {
            val on = WirelessDebugSetting.isOn(contentResolver)
            tile.state = if (on) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
            if (Build.VERSION.SDK_INT >= 29) tile.subtitle = if (on) "On" else "Off"
        }
        tile.updateTile()
    }
}
