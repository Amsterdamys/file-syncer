package dev.screensync.screensync

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Answers the app's own channel: the phone's name, the file picker, the index. */
class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "screensync/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceName" -> result.success(deviceName())
                    "pickFiles" -> pickFiles(result)
                    "copyToCache" -> copyToCache(
                        call.argument<String>("uri"),
                        call.argument<String>("name"),
                        result,
                    )
                    "scanFiles" -> {
                        scanFiles(call.argument<List<String>>("paths") ?: emptyList())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** The name the user gave the phone in its settings, else its model. */
    private fun deviceName(): String =
        Settings.Global.getString(contentResolver, "device_name")
            ?.takeIf { it.isNotBlank() }
            ?: Build.MODEL

    /** Opens the system's picker: any kind of file, any number at once. */
    private fun pickFiles(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.success(emptyList<Any>())
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        pendingPick = result
        try {
            startActivityForResult(intent, PICK_FILES)
        } catch (e: ActivityNotFoundException) {
            pendingPick = null
            result.success(emptyList<Any>())
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_FILES) return
        val result = pendingPick ?: return
        pendingPick = null
        val uris = mutableListOf<Uri>()
        if (resultCode == Activity.RESULT_OK && data != null) {
            val clip = data.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) uris.add(clip.getItemAt(i).uri)
            } else {
                data.data?.let { uris.add(it) }
            }
        }
        result.success(uris.map { describe(it) })
    }

    /**
     * What the app needs to find a picked document's real path, so it can
     * send it from where it is: its provider, its id there, and the path the
     * system knows for it, if any.
     */
    private fun describe(uri: Uri): Map<String, String?> {
        var name: String? = null
        var data: String? = null
        try {
            contentResolver.query(uri, null, null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val n = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (n >= 0) name = c.getString(n)
                    val d = c.getColumnIndex(MediaStore.MediaColumns.DATA)
                    if (d >= 0) data = c.getString(d)
                }
            }
        } catch (e: Exception) {
            // A provider that can't be asked: the app falls back to a copy.
        }
        val docId = try {
            DocumentsContract.getDocumentId(uri)
        } catch (e: Exception) {
            ""
        }
        if (data == null) data = mediaPath(uri.authority, docId)
        return mapOf(
            "uri" to uri.toString(),
            "authority" to (uri.authority ?: ""),
            "docId" to docId,
            "data" to data,
            "name" to name,
        )
    }

    /** The path of a picture, video or download the media store knows by number. */
    private fun mediaPath(authority: String?, docId: String): String? {
        val media = authority == "com.android.providers.media.documents"
        val download = authority == "com.android.providers.downloads.documents" &&
            docId.startsWith("msf:")
        if (!media && !download) return null
        val id = docId.substringAfter(':', "").toLongOrNull() ?: return null
        return try {
            contentResolver.query(
                MediaStore.Files.getContentUri("external"),
                arrayOf(MediaStore.MediaColumns.DATA),
                "${MediaStore.MediaColumns._ID} = ?",
                arrayOf(id.toString()),
                null,
            )?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
        } catch (e: Exception) {
            null
        }
    }

    /** Copies a document that has no path of its own into the app's cache. */
    private fun copyToCache(uri: String?, name: String?, result: MethodChannel.Result) {
        if (uri == null) {
            result.error("copy", "no document", null)
            return
        }
        Thread {
            try {
                val dir = File(cacheDir, "picked/${System.nanoTime()}")
                dir.mkdirs()
                val safe = (name ?: "file").replace('/', '_').ifBlank { "file" }
                val out = File(dir, safe)
                val input = contentResolver.openInputStream(Uri.parse(uri))
                    ?: throw IllegalStateException("can't open the document")
                input.use { from -> out.outputStream().use { to -> from.copyTo(to) } }
                runOnUiThread { result.success(out.absolutePath) }
            } catch (e: Exception) {
                runOnUiThread { result.error("copy", e.message, null) }
            }
        }.start()
    }

    /** Tells the phone's index about saved files, so the gallery shows them. */
    private fun scanFiles(paths: List<String>) {
        if (paths.isEmpty()) return
        MediaScannerConnection.scanFile(applicationContext, paths.toTypedArray(), null, null)
    }

    private companion object {
        const val PICK_FILES = 4711
    }
}
