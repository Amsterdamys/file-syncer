package dev.screensync.screensync

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

/**
 * What a record of Activity, and a file in a list that was sent, does
 * with its file: it is handed to the app the phone has for it, and its
 * folder is shown in the phone's file manager. Both say whether anything
 * was started; neither throws.
 */
object Files {
    private const val STORAGE = "com.android.externalstorage.documents"
    private val main = Handler(Looper.getMainLooper())

    /**
     * Opens the document at [uri], or the file at [path], with the
     * phone's viewer for it, or with its question which app to use.
     * Another app cannot read a path, so it is let read one address: the
     * document's own; for a file the app saved, the one the phone's media
     * store has for it (it indexes the file if it has not yet); for
     * somebody else's file, the one it has in the folder the user gave
     * the app.
     */
    fun open(context: Context, uri: String?, path: String?, result: MethodChannel.Result) {
        if (uri != null) {
            result.success(view(context, Uri.parse(uri), null))
            return
        }
        val file = if (path == null) null else File(path)
        if (file == null || !file.isFile) {
            result.success(false)
            return
        }
        if (!own(file)) {
            val address = Documents.addressOf(context, file.path)
            result.success(address != null && view(context, address, file))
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
            ) { _, found ->
                main.post {
                    if (answered) return@post
                    answer(found != null && view(context, found, file))
                }
            }
        } catch (e: Exception) {
            answer(false)
        }
    }

    /** Whether the app can open [file] by its path: one it saved itself. */
    private fun own(file: File): Boolean = try {
        FileInputStream(file).close()
        true
    } catch (e: Exception) {
        false
    }

    /** Starts the viewer of what is at [address], and lets it read that. */
    private fun view(context: Context, address: Uri, file: File?): Boolean {
        val type = try {
            context.contentResolver.getType(address)
        } catch (e: Exception) {
            null
        } ?: file?.let {
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(it.extension.lowercase())
        } ?: "*/*"
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(address, type)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return start(context, view)
    }

    /**
     * Opens the web page at [address] in the browser the phone has (or
     * its question which one). Only `https` and `http` are taken. `false`
     * on a phone with no browser.
     */
    fun browse(context: Context, address: String?): Boolean {
        val page = try {
            Uri.parse(address ?: return false)
        } catch (e: Exception) {
            return false
        }
        if (page.scheme != "https" && page.scheme != "http") return false
        val view = Intent(Intent.ACTION_VIEW, page)
            .addCategory(Intent.CATEGORY_BROWSABLE)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return start(context, view)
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
