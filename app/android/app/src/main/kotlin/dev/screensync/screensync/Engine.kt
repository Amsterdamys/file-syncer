package dev.screensync.screensync

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.media.MediaScannerConnection
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The app's one Flutter engine. It belongs to the process, not to the
 * screen: the screen shows it while it is open, and [ReceiveService] keeps
 * it running, and with it the receiving, while the screen is closed.
 */
object Engine {
    private const val ID = "main"

    /** The screen, while there is one; some calls need it. */
    var activity: MainActivity? = null

    private var channel: MethodChannel? = null

    /** The engine, started on first use. Call on the main thread. */
    fun get(context: Context): FlutterEngine {
        FlutterEngineCache.getInstance().get(ID)?.let { return it }
        val app = context.applicationContext
        val engine = FlutterEngine(app)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "screensync/phone").also {
            it.setMethodCallHandler { call, result -> handle(app, call, result) }
        }
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ID, engine)
        return engine
    }

    /**
     * What another app shared and the app has not taken yet: it takes it
     * when it hears of it, or, when the share started the app, once it
     * runs (`takeShare`). A later share takes an earlier one's place.
     */
    private var share: MainActivity.Share? = null

    /** Another app shared something: the app is told, and takes it. */
    fun shared(share: MainActivity.Share) {
        this.share = share
        channel?.invokeMethod("shared", null)
    }

    /** A button of the question's notification was tapped. */
    fun answer(save: Boolean) {
        channel?.invokeMethod("answer", save)
    }

    /** Copy of a text's notification was tapped. */
    fun copyTapped() {
        channel?.invokeMethod("copyTapped", null)
    }

    /**
     * Android did not replace the app with the update it was handed: the
     * user said no to its question ([aborted]), or it could not install it.
     */
    fun updateEnded(aborted: Boolean) {
        channel?.invokeMethod("updateEnded", aborted)
    }

    private fun handle(app: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "deviceName" -> result.success(deviceName(app))
            "maker" -> result.success(Build.MANUFACTURER ?: "")
            "pickFiles" -> activity?.pickFiles(result) ?: result.success(emptyList<Any>())
            "pickMedia" -> activity?.pickMedia(result) ?: result.success(emptyList<Any>())
            "pickFolder" -> activity?.pickFolder(
                call.argument<String>("docId"),
                call.argument<Boolean>("keep") == true,
                call.argument<Boolean>("read") != false,
                result,
            ) ?: result.success(null)
            "sdk" -> result.success(Build.VERSION.SDK_INT)
            "docStat" -> Documents.stat(
                app,
                call.argument<String>("uri"),
                call.argument<String>("path"),
                result,
            )
            "docOpen" -> Documents.open(
                app,
                call.argument<String>("uri"),
                call.argument<String>("path"),
                (call.argument<Number>("from") ?: 0).toLong(),
                result,
            )
            "docRead" -> Documents.read(
                call.argument<Int>("id") ?: 0,
                call.argument<Int>("most") ?: 0,
                result,
            )
            "docClose" -> Documents.close(call.argument<Int>("id") ?: 0, result)
            "docLetGo" -> Documents.letGo(app, call.argument<String>("uri"), result)
            "docList" -> Documents.list(app, call.argument<String>("path"), result)
            "docFolders" -> Documents.folders(
                app,
                call.argument<List<String>>("kept") ?: emptyList(),
                call.argument<List<String>>("gone") ?: emptyList(),
                result,
            )
            "copyToCache" -> activity?.copyToCache(
                call.argument<String>("uri"),
                call.argument<String>("name"),
                result,
            ) ?: result.error("copy", "no screen", null)
            "takeShare" -> {
                // Handed over once.
                val taken = share
                share = null
                val screen = activity
                if (taken == null || screen == null) {
                    result.success(null)
                } else {
                    screen.describeShare(taken, result)
                }
            }
            "cancelCopy" -> {
                activity?.cancelCopy()
                result.success(null)
            }
            "smallPicture" -> Pictures.make(
                app,
                call.argument<String>("uri"),
                call.argument<String>("path"),
                call.argument<Int>("side") ?: 0,
                result,
            )
            "openFile" -> Files.open(
                activity ?: app,
                call.argument<String>("uri"),
                call.argument<String>("path"),
                result,
            )
            "revealFile" -> result.success(
                Files.reveal(activity ?: app, call.argument<String>("path")),
            )
            "openAddress" -> result.success(
                Files.browse(activity ?: app, call.argument<String>("address")),
            )
            "scanFiles" -> {
                val paths = call.argument<List<String>>("paths") ?: emptyList()
                if (paths.isNotEmpty()) {
                    MediaScannerConnection.scanFile(app, paths.toTypedArray(), null, null)
                }
                result.success(null)
            }
            "background" -> {
                val on = call.argument<Boolean>("on") == true
                Background.save(
                    app,
                    on,
                    call.argument<String>("text"),
                    call.argument<String>("listening"),
                    call.argument<String>("events"),
                )
                try {
                    ReceiveService.update(app, start = on)
                    result.success(null)
                } catch (e: Exception) {
                    // The system doesn't let it start right now.
                    result.error("service", e.message, null)
                }
            }
            // Files are shared by link, or not any more: the app runs on
            // meanwhile without its screen, also where it receives only
            // while it is open. Nothing is written down about it.
            "sharing" -> {
                val on = call.argument<Boolean>("on") == true
                Background.sharing = if (on) call.argument<String>("text") else null
                Awake.share(app, on)
                try {
                    ReceiveService.update(app, start = on)
                    result.success(null)
                } catch (e: Exception) {
                    // The link works while the app is on the screen.
                    result.error("service", e.message, null)
                }
            }
            "shareText" -> {
                activity?.shareText(call.argument<String>("text") ?: "")
                result.success(null)
            }
            "hold" -> {
                Awake.hold(app, call.argument<Boolean>("on") == true)
                result.success(null)
            }
            "notice" -> {
                Notices.show(
                    app,
                    call.argument<String>("id") ?: "",
                    call.argument<String>("title") ?: "",
                    call.argument<String>("text") ?: "",
                    call.argument<String>("save"),
                    call.argument<String>("decline"),
                    call.argument<String>("copy"),
                    call.argument<String>("hidden"),
                )
                result.success(null)
            }
            // Here and not through Flutter's own clipboard: that one needs
            // the screen, and Copy in a notification is tapped without it.
            "copy" -> {
                try {
                    val clipboard =
                        app.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    clipboard.setPrimaryClip(
                        ClipData.newPlainText("text", call.argument<String>("text") ?: ""),
                    )
                    result.success(null)
                } catch (e: Exception) {
                    // Too long for the clipboard, or the phone refused: the
                    // app shows the text again, so that it isn't lost.
                    result.error("copy", e.message, null)
                }
            }
            "installUpdate" -> Update.install(app, call.argument<String>("path"), result)
            "cancelNotice" -> {
                Notices.cancel(app, call.argument<String>("id") ?: "")
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** The name the user gave the phone in its settings, else its model. */
    private fun deviceName(app: Context): String =
        Settings.Global.getString(app.contentResolver, "device_name")
            ?.takeIf { it.isNotBlank() }
            ?: Build.MODEL
}
