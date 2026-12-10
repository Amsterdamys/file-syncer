package local.tools.wirelessdebugtile

import android.Manifest
import android.app.Activity
import android.app.StatusBarManager
import android.content.ComponentName
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast

class MainActivity : Activity() {
    private lateinit var permissionLine: TextView
    private lateinit var stateLine: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pad = (16 * resources.displayMetrics.density).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad * 2, pad, pad)
        }
        permissionLine = TextView(this).apply { textSize = 18f }
        stateLine = TextView(this).apply { textSize = 18f }
        val hint = TextView(this).apply {
            text = "Grant the permission once from a computer:"
            setPadding(0, pad, 0, 0)
        }
        val cmd = TextView(this).apply {
            text = "adb shell pm grant local.tools.wirelessdebugtile android.permission.WRITE_SECURE_SETTINGS"
            setTextIsSelectable(true)
            typeface = android.graphics.Typeface.MONOSPACE
        }
        root.addView(permissionLine)
        root.addView(stateLine)
        root.addView(hint)
        root.addView(cmd)
        if (Build.VERSION.SDK_INT >= 33) {
            root.addView(Button(this).apply {
                text = "Add the tile to quick settings"
                setOnClickListener { requestTile() }
            })
        } else {
            root.addView(TextView(this).apply {
                text = "Add the tile from the quick settings editor (pencil icon)."
                setPadding(0, pad, 0, 0)
            })
        }
        setContentView(root)
    }

    override fun onResume() {
        super.onResume()
        val granted = checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) ==
            PackageManager.PERMISSION_GRANTED
        permissionLine.text = "Permission WRITE_SECURE_SETTINGS: " + if (granted) "granted" else "not granted"
        stateLine.text = "Wireless debugging: " +
            if (WirelessDebugSetting.isOn(contentResolver)) "on" else "off"
    }

    private fun requestTile() {
        if (Build.VERSION.SDK_INT < 33) return
        val sbm = getSystemService(StatusBarManager::class.java)
        sbm.requestAddTileService(
            ComponentName(this, WirelessDebugTileService::class.java),
            "Wireless debugging",
            Icon.createWithResource(this, R.drawable.ic_tile),
            mainExecutor
        ) { code -> Toast.makeText(this, "Result code: $code", Toast.LENGTH_LONG).show() }
    }
}
