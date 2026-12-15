package dev.screensync.screensync

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * What a record of Activity does with its file: hands it to the app the
 * phone has for such a file, and shows its folder in the phone's file
 * manager. Both say whether anything was started; neither throws.
 */
object Files {
    private const val STORAGE = "com.android.externalstorage.documents"
    private val main = Handler(Looper.getMainLooper())

    /**
     * Opens the file at [path] with the phone's viewer for it, or with its
     * question which app to use. Another app cannot read a path: the
     * phone's media store is asked for the file's own address there (it
     * indexes the file if it has not yet), and the viewer is let read
     * that one address.
     */
    fun open(context: Context, path: String?, result: MethodChannel.Result) {
        val file = if (path == null) null else File(path)
        if (file == null || !file.isFile) {
            result.success(false)
            return
        }
        var answered = false
        fun answer(opened: Boolean) {
            if (answered) return
            answered = true
            result.success(opened)
        }
        // A media store that never answers is "could not be opened".
        main.postDelayed({ answer(false) }, 8000)
        try {
            MediaScannerConnection.scanFile(
                context.applicationContext,
                arrayOf(file.path),
                null,
            ) { _, uri ->
                main.post {
                    if (answered) return@post
                    if (uri == null) {
                        answer(false)
                        return@post
                    }
                    val type = context.contentResolver.getType(uri)
                        ?: MimeTypeMap.getSingleton()
                            .getMimeTypeFromExtension(file.extension.lowercase())
                        ?: "*/*"
                    val view = Intent(Intent.ACTION_VIEW)
                        .setDataAndType(uri, type)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    answer(start(context, view))
                }
            }
        } catch (e: Exception) {
            answer(false)
        }
    }

    /**
     * Opens the phone's file manager at the folder of the file at [path],
     * where the phone has one that takes a folder so (Android's own Files
     * does). `false` for a folder outside the shared storage and on a
     * phone that has nothing for it.
     */
    fun reveal(context: Context, path: String?): Boolean {
        val folder = (if (path == null) null else File(path).parentFile) ?: return false
        if (!folder.isDirectory) return false
        val docId = docIdOf(folder.path) ?: return false
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(
                DocumentsContract.buildDocumentUri(STORAGE, docId),
                DocumentsContract.Document.MIME_TYPE_DIR,
            )
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return start(context, view)
    }

    /**
     * [folder] as the phone's storage names it: `primary:Download/Trip`
     * for the built-in storage, `1A2B-3C4D:Trip` for a card.
     */
    private fun docIdOf(folder: String): String? {
        val primary = Environment.getExternalStorageDirectory().path
        if (folder == primary) return "primary:"
        if (folder.startsWith("$primary/")) {
            return "primary:" + folder.substring(primary.length + 1)
        }
        val parts = folder.removePrefix("/storage/").split("/", limit = 2)
        if (!folder.startsWith("/storage/") || parts[0].isEmpty() || parts[0] == "emulated") {
            return null
        }
        return parts[0] + ":" + (parts.getOrNull(1) ?: "")
    }

    private fun start(context: Context, intent: Intent): Boolean = try {
        context.startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        false
    }
}
