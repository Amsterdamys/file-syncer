package dev.screensync.screensync

import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "screensync/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceName" -> result.success(deviceName())
                    else -> result.notImplemented()
                }
            }
    }

    /** The name the user gave the phone in its settings, else its model. */
    private fun deviceName(): String =
        Settings.Global.getString(contentResolver, "device_name")
            ?.takeIf { it.isNotBlank() }
            ?: Build.MODEL
}
