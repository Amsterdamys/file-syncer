package dev.screensync.screensync

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** The app's screen, and what needs one: the system's file and folder pickers. */
class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null
    private var pendingFolder: MethodChannel.Result? = null

    /** The screen shows the app's one engine and doesn't end it. */
    override fun provideFlutterEngine(context: Context): FlutterEngine = Engine.get(context)

    override fun onCreate(savedInstanceState: Bundle?) {
        Engine.activity = this
        super.onCreate(savedInstanceState)
    }

    override fun onDestroy() {
        if (Engine.activity === this) Engine.activity = null
        pendingPick?.success(emptyList<Any>())
        pendingPick = null
        pendingFolder?.success(null)
        pendingFolder = null
        super.onDestroy()
    }

    /**
     * Opens the system's folder chooser, at the folder the phone's storage
     * knows as [docId] when there is one. Answers with the picked folder's
     * provider and its id there, or with nothing.
     */
    fun pickFolder(docId: String?, result: MethodChannel.Result) {
        if (pendingFolder != null) {
            result.success(null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        if (docId != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            intent.putExtra(
                DocumentsContract.EXTRA_INITIAL_URI,
                DocumentsContract.buildDocumentUri(STORAGE, docId),
            )
        }
        pendingFolder = result
        try {
            startActivityForResult(intent, PICK_FOLDER)
        } catch (e: ActivityNotFoundException) {
            pendingFolder = null
            result.success(null)
        }
    }

    private fun folderPicked(resultCode: Int, data: Intent?) {
        val result = pendingFolder ?: return
        pendingFolder = null
        val tree = if (resultCode == Activity.RESULT_OK) data?.data else null
        val docId = try {
            tree?.let { DocumentsContract.getTreeDocumentId(it) }
        } catch (e: Exception) {
            null
        }
        if (tree == null || docId == null) {
            result.success(null)
            return
        }
        result.success(mapOf("authority" to (tree.authority ?: ""), "docId" to docId))
    }

    /** Opens the system's picker: any kind of file, any number at once. */
    fun pickFiles(result: MethodChannel.Result) {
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
        if (requestCode == PICK_FOLDER) {
            folderPicked(resultCode, data)
            return
        }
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
    fun copyToCache(uri: String?, name: String?, result: MethodChannel.Result) {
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

    private companion object {
        const val PICK_FILES = 4711
        const val PICK_FOLDER = 4712
        const val STORAGE = "com.android.externalstorage.documents"
    }
}
