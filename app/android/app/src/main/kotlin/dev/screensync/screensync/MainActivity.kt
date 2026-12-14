package dev.screensync.screensync

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.ext.SdkExtensions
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

    /**
     * Opens the system's photo picker: photos and videos, any number at
     * once. Where the phone has no photo picker, the picker of documents
     * opens instead and shows only pictures and videos. What was picked is
     * answered as [pickFiles] answers it.
     */
    fun pickMedia(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.success(emptyList<Any>())
            return
        }
        pendingPick = result
        for (intent in listOfNotNull(photoPicker(), mediaDocuments())) {
            try {
                startActivityForResult(intent, PICK_FILES)
                return
            } catch (e: ActivityNotFoundException) {
                // The next one is tried.
            } catch (e: SecurityException) {
                // The same.
            }
        }
        pendingPick = null
        result.success(emptyList<Any>())
    }

    /**
     * The photo picker this phone has, or nothing: the system's own from
     * Android 13, and on Android 11 and 12 where the system's update has
     * brought it; on older phones the one Google Play services bring.
     * With no type it offers photos and videos.
     */
    private fun photoPicker(): Intent? {
        val own = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2)
        if (own) {
            return Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                val most = MediaStore.getPickImagesMaxLimit()
                if (most > 1) putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, most)
            }
        }
        val backport = Intent(GMS_PICK_IMAGES)
        val there = packageManager.resolveActivity(
            backport,
            PackageManager.MATCH_DEFAULT_ONLY or PackageManager.MATCH_SYSTEM_ONLY,
        )
        if (there == null) return null
        // The backport says nothing of its limit: the system's own is 100.
        return backport.apply { putExtra(GMS_PICK_IMAGES_MAX, 100) }
    }

    /** The picker of documents, showing only pictures and videos. */
    private fun mediaDocuments(): Intent =
        Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/*", "video/*"))
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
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
     * system knows for it, if any. And when the document itself was last
     * changed, or the photo taken, in milliseconds, where its provider
     * says so: the review shows it for a file that is sent as a copy,
     * whose own time is that of the copying.
     */
    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var data: String? = null
        var modified: Long? = null
        try {
            contentResolver.query(uri, null, null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val n = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (n >= 0) name = c.getString(n)
                    val d = c.getColumnIndex(MediaStore.MediaColumns.DATA)
                    if (d >= 0) data = c.getString(d)
                    modified = changedAt(c)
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
            "modified" to modified,
        )
    }

    /**
     * When the row [c] stands on was last changed: a document's
     * `last_modified`, a photo's `datetaken` (both in milliseconds), or the
     * media store's `date_modified` (in seconds). `null` when its provider
     * has none of them, or says nothing.
     */
    private fun changedAt(c: android.database.Cursor): Long? {
        for ((column, scale) in listOf(
            DocumentsContract.Document.COLUMN_LAST_MODIFIED to 1L,
            MediaStore.MediaColumns.DATE_TAKEN to 1L,
            MediaStore.MediaColumns.DATE_MODIFIED to 1000L,
        )) {
            val at = c.getColumnIndex(column)
            if (at < 0 || c.isNull(at)) continue
            val value = try {
                c.getLong(at)
            } catch (e: Exception) {
                continue
            }
            if (value > 0) return value * scale
        }
        return null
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

        /** The photo picker that Google Play services bring to older phones. */
        const val GMS_PICK_IMAGES = "com.google.android.gms.provider.action.PICK_IMAGES"
        const val GMS_PICK_IMAGES_MAX = "com.google.android.gms.provider.extra.PICK_IMAGES_MAX"
        const val STORAGE = "com.android.externalstorage.documents"
    }
}
