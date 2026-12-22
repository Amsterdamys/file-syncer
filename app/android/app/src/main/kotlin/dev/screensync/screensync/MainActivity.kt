package dev.screensync.screensync

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ComponentName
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

    /** Whether the folder that is being chosen is kept ([pickFolder]). */
    private var keepFolder = false

    /** Whether the folder that is being chosen will be read ([pickFolder]). */
    private var readFolder = true

    /** The screen shows the app's one engine and doesn't end it. */
    override fun provideFlutterEngine(context: Context): FlutterEngine = Engine.get(context)

    override fun onCreate(savedInstanceState: Bundle?) {
        Engine.activity = this
        super.onCreate(savedInstanceState)
        // A screen that Android makes again (the app was ended behind the
        // user's back) comes with the intent it was first made with: what
        // was shared then is not shared again.
        if (savedInstanceState == null) shared(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        shared(intent)
    }

    /**
     * Another app shared something and [ShareActivity] passed it on in
     * the extras of [intent]: it is kept for the app to take
     * ([Engine.shared]). Nothing for any other intent, and nothing for
     * one that comes from the recent apps, which is an old one.
     */
    private fun shared(intent: Intent?) {
        if (intent == null) return
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return
        val has = try {
            intent.hasExtra(SHARE_URIS) || intent.hasExtra(SHARE_TEXT)
        } catch (e: Exception) {
            false
        }
        if (!has) return
        val uris = try {
            @Suppress("DEPRECATION")
            intent.getParcelableArrayListExtra<Uri>(SHARE_URIS) ?: arrayListOf()
        } catch (e: Exception) {
            arrayListOf<Uri>()
        }
        val text = try {
            intent.getStringExtra(SHARE_TEXT)
        } catch (e: Exception) {
            null
        }
        // Taken: this screen's intent does not carry it any more.
        intent.removeExtra(SHARE_URIS)
        intent.removeExtra(SHARE_TEXT)
        if (uris.isEmpty() && text.isNullOrBlank()) return
        Engine.shared(Share(uris, text))
    }

    /**
     * Describes what was shared, for the app: each thing as [pickFiles]
     * describes a document, how many more are not taken at all, and the
     * text. Off the main thread: every thing is asked of its provider.
     */
    fun describeShare(share: Share, result: MethodChannel.Result) {
        Thread {
            val items = mutableListOf<Map<String, Any?>>()
            var refused = 0
            for (uri in share.uris) {
                val item = try {
                    describeShared(uri)
                } catch (e: Exception) {
                    null
                }
                if (item == null) refused++ else items.add(item)
            }
            runOnUiThread {
                result.success(
                    mapOf("items" to items, "unreadable" to refused, "text" to share.text),
                )
            }
        }.start()
    }

    /**
     * One shared thing, or nothing for what the app does not take: a
     * file named by its path that lies outside the phone's shared
     * storage, anything that is this app's own (another app could
     * otherwise have the user send the app's own files away), and any
     * other kind of address.
     */
    private fun describeShared(uri: Uri): Map<String, Any?>? {
        when (uri.scheme) {
            "content" -> {
                val authority = uri.authority ?: return null
                val provider = packageManager.resolveContentProvider(authority, 0)
                if (provider != null && provider.packageName == packageName) return null
                return describe(uri)
            }
            "file" -> {
                val file = File(uri.path ?: return null).canonicalFile
                if (!file.path.startsWith("/storage/") || !file.isFile) return null
                return mapOf(
                    "uri" to Uri.fromFile(file).toString(),
                    "authority" to "",
                    "docId" to "",
                    "data" to file.path,
                    "name" to file.name,
                    "modified" to file.lastModified().takeIf { it > 0 },
                )
            }
            else -> return null
        }
    }

    /**
     * Android's own sheet with the apps a [text] can be given to. This
     * app takes shares itself (ShareActivity): it is left out of the list.
     */
    fun shareText(text: String) {
        val send = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, text)
        val sheet = Intent.createChooser(send, null)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            sheet.putExtra(
                Intent.EXTRA_EXCLUDE_COMPONENTS,
                arrayOf(ComponentName(this, ShareActivity::class.java)),
            )
        }
        try {
            startActivity(sheet)
        } catch (e: ActivityNotFoundException) {
            // A phone without such a sheet: the text can be copied.
        }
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
     * provider and its id there, or with nothing. The app may read what
     * lies in a picked folder ([Documents]); with [keep] also after the
     * phone restarts, as the folder of an auto-sync rule must be. Without
     * [read] nothing is remembered of the leave: the folder is one that
     * files are saved into, by its path.
     */
    fun pickFolder(docId: String?, keep: Boolean, read: Boolean, result: MethodChannel.Result) {
        if (pendingFolder != null) {
            result.success(null)
            return
        }
        keepFolder = keep
        readFolder = read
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
        if (readFolder) Documents.pickedFolder(applicationContext, tree, keepFolder)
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
        // The leave for them must outlive this screen: a send goes on
        // when the app is swiped away.
        for (uri in uris) Documents.hold(applicationContext, uri)
        result.success(uris.map { describe(it) })
    }

    /**
     * What the app needs to find a picked document's real path, so it can
     * send it from where it is: its provider, its id there, and the path the
     * system knows for it, if any. And when the document itself was last
     * changed, or the photo taken, in milliseconds, where its provider
     * says so: the review shows it for a file that is sent as a copy,
     * whose own time is that of the copying. And its size (`bytes`),
     * where its provider says it: a document that has no path the app
     * can read is then read at its address ([Documents]), and only one
     * whose size nobody knows is copied first.
     */
    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var data: String? = null
        var modified: Long? = null
        var bytes: Long? = null
        try {
            contentResolver.query(uri, null, null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val n = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (n >= 0) name = c.getString(n)
                    val d = c.getColumnIndex(MediaStore.MediaColumns.DATA)
                    if (d >= 0) data = c.getString(d)
                    val b = c.getColumnIndex(OpenableColumns.SIZE)
                    if (b >= 0 && !c.isNull(b)) bytes = c.getLong(b)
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
            "bytes" to bytes,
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

    /** The copy that is being made is given up ([cancelCopy]). */
    @Volatile
    private var copyCancelled = false

    /** Gives up the copy that is being made, if one is: it ends as failed. */
    fun cancelCopy() {
        copyCancelled = true
    }

    /**
     * Copies a document that has no path of its own into the app's cache,
     * into a folder of its own, under its own name made harmless.
     */
    fun copyToCache(uri: String?, name: String?, result: MethodChannel.Result) {
        if (uri == null) {
            result.error("copy", "no document", null)
            return
        }
        copyCancelled = false
        Thread {
            val dir = File(cacheDir, "picked/${System.nanoTime()}")
            val out = File(dir, safeName(name))
            try {
                dir.mkdirs()
                val from = Uri.parse(uri)
                val input = (
                    if (from.scheme == "file") {
                        // Only out of the phone's shared storage.
                        val file = File(from.path ?: "").canonicalFile
                        if (!file.path.startsWith("/storage/")) {
                            throw IllegalStateException("not in the shared storage")
                        }
                        file.inputStream()
                    } else {
                        contentResolver.openInputStream(from)
                    }
                    ) ?: throw IllegalStateException("can't open the document")
                input.use { source ->
                    out.outputStream().use { to ->
                        val buffer = ByteArray(256 * 1024)
                        while (true) {
                            if (copyCancelled) throw IllegalStateException("cancelled")
                            val read = source.read(buffer)
                            if (read < 0) break
                            to.write(buffer, 0, read)
                        }
                    }
                }
                runOnUiThread { result.success(out.absolutePath) }
            } catch (e: Exception) {
                // No half of a copy is left behind.
                out.delete()
                dir.delete()
                runOnUiThread { result.error("copy", "can't copy the document", null) }
            }
        }.start()
    }

    /**
     * [name] as the name of a file in a folder of the app: no way out of
     * the folder, no sign a file system refuses, not hidden, not too long.
     */
    private fun safeName(name: String?): String {
        val clean = (name ?: "")
            .map { if (it == '/' || it == '\\' || it.code < 32 || it.code == 127) '_' else it }
            .joinToString("")
            .trim()
            .trimStart('.')
        if (clean.isBlank()) return "file"
        // A file's name may be 255 bytes long; letters take up to four.
        var short = clean
        while (short.toByteArray().size > 200) short = short.dropLast(1)
        // The end of the name says what kind of file it is: it is kept.
        if (short.length < clean.length) {
            val dot = clean.lastIndexOf('.')
            val kind = if (dot > 0 && clean.length - dot <= 10) clean.substring(dot) else ""
            if (kind.isNotEmpty()) short = short.dropLast(kind.length) + kind
        }
        return short
    }

    /** What another app shared, as [ShareActivity] passed it on. */
    class Share(val uris: List<Uri>, val text: String?)

    companion object {
        /** What the intent carries that [ShareActivity] passes a share on with. */
        const val SHARE_URIS = "dev.screensync.screensync.share.uris"
        const val SHARE_TEXT = "dev.screensync.screensync.share.text"

        private const val PICK_FILES = 4711
        private const val PICK_FOLDER = 4712

        /** The photo picker that Google Play services bring to older phones. */
        private const val GMS_PICK_IMAGES = "com.google.android.gms.provider.action.PICK_IMAGES"
        private const val GMS_PICK_IMAGES_MAX = "com.google.android.gms.provider.extra.PICK_IMAGES_MAX"
        private const val STORAGE = "com.android.externalstorage.documents"
    }
}
