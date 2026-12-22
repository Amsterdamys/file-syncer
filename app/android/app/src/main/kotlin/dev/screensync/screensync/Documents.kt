package dev.screensync.screensync

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.util.Size
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * The files the app cannot read by their paths. Since the app has no
 * access to all files, Android lets it open by a path only what it saved
 * itself. Everything else it reads with the leave the user gave: for one
 * document (its address, from the chooser of files), or for a folder and
 * all that lies in it (from the chooser of folders).
 *
 * A file is named here by its address (`uri`) or by its path (`path`). A
 * path is opened plainly where Android lets the app, and else through
 * the folder the user gave that it lies in.
 */
object Documents {
    private const val STORAGE = "com.android.externalstorage.documents"

    /** The deepest folder inside a listed folder that is looked into. */
    private const val MAX_DEPTH = 24

    private val main = Handler(Looper.getMainLooper())
    private val workers = Executors.newCachedThreadPool()

    /** The folders the user picked since the app started, newest last. */
    private val picked = CopyOnWriteArrayList<Uri>()

    private class Reading(val pfd: ParcelFileDescriptor?, val stream: InputStream)

    private val readings = ConcurrentHashMap<Int, Reading>()
    private val nextReading = AtomicInteger(1)

    /** The app has no leave for it. */
    private class NoLeave : Exception()

    /**
     * The user picked the folder at [tree]: the app may read it until the
     * phone restarts, and from then on as well when it is [keep]-ed (the
     * folder of an auto-sync rule).
     */
    fun pickedFolder(context: Context, tree: Uri, keep: Boolean) {
        picked.remove(tree)
        picked.add(tree)
        hold(context, tree, folder = true)
        if (!keep) return
        try {
            context.contentResolver.takePersistableUriPermission(
                tree,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (e: SecurityException) {
            // It is read until the phone restarts, and chosen again then.
        }
    }

    /**
     * Keeps the leave the user gave for [uri] (a document, or a [folder]
     * and all in it) for as long as the phone runs. As Android hands it
     * over, the leave belongs to the app's screen and ends with it: a
     * send that still waits or runs when the user swipes the app away
     * could read nothing more. Given on by the app to itself, it belongs
     * to no screen.
     */
    fun hold(context: Context, uri: Uri, folder: Boolean = false) {
        try {
            context.grantUriPermission(
                context.packageName,
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    (if (folder) Intent.FLAG_GRANT_PREFIX_URI_PERMISSION else 0),
            )
        } catch (e: Exception) {
            // It is read for as long as the app's screen lives.
        }
    }

    /**
     * The app is done with the document at [uri]: what [hold] kept of
     * the leave for it is given back.
     */
    fun letGo(context: Context, uri: String?, result: MethodChannel.Result) {
        if (uri != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                context.revokeUriPermission(
                    context.packageName,
                    Uri.parse(uri),
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )
            } catch (e: Exception) {
                // It ends when the phone restarts.
            }
        }
        result.success(null)
    }

    /**
     * The auto-sync rules copy from the folders at [kept]: a folder that
     * was picked since the app started and holds one of them is kept from
     * now on, also after the phone restarts (a rule may be made for a
     * folder that was picked only to be sent). They copied from the
     * folders at [gone] before and no longer do: a kept folder that holds
     * one of those and none of [kept] is let go of.
     *
     * Nothing else is ever let go of here: a rule whose folder lost the
     * user's leave copies nothing until the folder is chosen again.
     */
    fun folders(
        context: Context,
        kept: List<String>,
        gone: List<String>,
        result: MethodChannel.Result,
    ) {
        workers.execute {
            try {
                val wanted = kept.mapNotNull { docIdOf(it) }
                val over = gone.mapNotNull { docIdOf(it) }
                val resolver = context.contentResolver
                fun idOf(tree: Uri): String? = try {
                    if (tree.authority == STORAGE) DocumentsContract.getTreeDocumentId(tree) else null
                } catch (e: Exception) {
                    null
                }
                for (tree in picked) {
                    val id = idOf(tree) ?: continue
                    if (wanted.none { covers(id, it) }) continue
                    try {
                        resolver.takePersistableUriPermission(
                            tree,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION,
                        )
                    } catch (e: Exception) {
                        // It is read until the phone restarts, and chosen again then.
                    }
                }
                if (over.isNotEmpty()) {
                    for (held in resolver.persistedUriPermissions) {
                        val tree = held.uri
                        val id = idOf(tree) ?: continue
                        if (over.none { covers(id, it) }) continue
                        if (wanted.any { covers(id, it) }) continue
                        try {
                            resolver.releasePersistableUriPermission(
                                tree,
                                Intent.FLAG_GRANT_READ_URI_PERMISSION,
                            )
                        } catch (e: Exception) {
                            // It stays until the app is removed.
                        }
                    }
                }
            } catch (e: Exception) {
                // Nothing was kept or let go of.
            }
            main.post { result.success(null) }
        }
    }

    /**
     * Answers with the size (`bytes`) of the file and when it was last
     * changed (`modified`, in milliseconds); `null` for one that is not
     * there. A path is asked plainly: Android says this much of any file.
     */
    fun stat(context: Context, uri: String?, path: String?, result: MethodChannel.Result) {
        workers.execute {
            try {
                val said: Map<String, Any>? = if (uri != null) {
                    statOf(context.contentResolver, Uri.parse(uri))
                } else {
                    val file = File(path ?: "")
                    if (!file.isFile) {
                        null
                    } else {
                        mapOf("bytes" to file.length(), "modified" to file.lastModified())
                    }
                }
                main.post { result.success(said) }
            } catch (e: SecurityException) {
                main.post { result.error("access", null, null) }
            } catch (e: Exception) {
                main.post { result.error("stat", e.javaClass.simpleName, null) }
            }
        }
    }

    private fun statOf(resolver: ContentResolver, uri: Uri): Map<String, Any>? =
        resolver.query(
            uri,
            arrayOf(Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED),
            null,
            null,
            null,
        )?.use { c ->
            if (!c.moveToFirst()) return null
            val size = c.getColumnIndex(Document.COLUMN_SIZE)
            val at = c.getColumnIndex(Document.COLUMN_LAST_MODIFIED)
            if (size < 0 || c.isNull(size)) return null
            mapOf(
                "bytes" to c.getLong(size),
                "modified" to (if (at < 0 || c.isNull(at)) 0L else c.getLong(at)),
            )
        }

    /**
     * Opens the file for reading from its byte [from] on, and answers
     * with the number its reading goes by ([read], [close]).
     */
    fun open(
        context: Context,
        uri: String?,
        path: String?,
        from: Long,
        result: MethodChannel.Result,
    ) {
        workers.execute {
            var reading: Reading? = null
            try {
                reading = begin(context, uri, path)
                skip(reading, from)
                val id = nextReading.getAndIncrement()
                readings[id] = reading
                main.post { result.success(id) }
            } catch (e: Exception) {
                reading?.let(::end)
                val code = when (e) {
                    is NoLeave, is SecurityException -> "access"
                    is FileNotFoundException -> "gone"
                    else -> "open"
                }
                main.post { result.error(code, e.javaClass.simpleName, null) }
            }
        }
    }

    private fun begin(context: Context, uri: String?, path: String?): Reading {
        val resolver = context.contentResolver
        if (uri != null) return through(resolver, Uri.parse(uri))
        val file = File(path ?: throw FileNotFoundException())
        if (!file.isFile) throw FileNotFoundException()
        try {
            // What the app saved itself, and anything on an old Android.
            return Reading(null, FileInputStream(file))
        } catch (e: IOException) {
            // Somebody else's: through the folder the user gave.
        }
        val docId = docIdOf(file.path) ?: throw NoLeave()
        val tree = treeFor(context, docId) ?: throw NoLeave()
        return through(resolver, DocumentsContract.buildDocumentUriUsingTree(tree, docId))
    }

    private fun through(resolver: ContentResolver, uri: Uri): Reading {
        val pfd = resolver.openFileDescriptor(uri, "r") ?: throw FileNotFoundException()
        return Reading(pfd, FileInputStream(pfd.fileDescriptor))
    }

    /** Moves [reading] to its byte [from]: at once where the file allows it. */
    private fun skip(reading: Reading, from: Long) {
        if (from <= 0) return
        val stream = reading.stream
        if (stream is FileInputStream) {
            try {
                stream.channel.position(from)
                return
            } catch (e: IOException) {
                // Not a file that has places: read up to there.
            }
        }
        var left = from
        val buffer = ByteArray(64 * 1024)
        while (left > 0) {
            val read = stream.read(buffer, 0, minOf(left, buffer.size.toLong()).toInt())
            if (read < 0) break
            left -= read
        }
    }

    /**
     * Answers with the next bytes of the reading [id], [most] of them
     * unless the file ends before; none at its end.
     */
    fun read(id: Int, most: Int, result: MethodChannel.Result) {
        val reading = readings[id]
        if (reading == null || most <= 0) {
            result.error("read", "no such reading", null)
            return
        }
        workers.execute {
            try {
                val buffer = ByteArray(most)
                var have = 0
                while (have < most) {
                    val read = reading.stream.read(buffer, have, most - have)
                    if (read < 0) break
                    have += read
                }
                val bytes = if (have == most) buffer else buffer.copyOf(have)
                main.post { result.success(bytes) }
            } catch (e: Exception) {
                main.post { result.error("read", e.javaClass.simpleName, null) }
            }
        }
    }

    /** Lets go of the reading [id]. */
    fun close(id: Int, result: MethodChannel.Result) {
        val reading = readings.remove(id)
        if (reading != null) workers.execute { end(reading) }
        result.success(null)
    }

    private fun end(reading: Reading) {
        try {
            reading.stream.close()
        } catch (e: Exception) {
            // Closed all the same.
        }
        try {
            reading.pfd?.close()
        } catch (e: Exception) {
            // The same.
        }
    }

    /**
     * Answers with every file of the folder at [path] and of the folders
     * in it: `names` (each file's place inside the folder, its parts
     * joined with `/`), `bytes` and `modified` (milliseconds), one of each
     * for a file, and `complete`, which is `false` when a folder inside
     * could not be looked into. Hidden files and folders are left out.
     *
     * In place of them `problem`: `gone` for a folder that is not there,
     * `noAccess` for one the app has no leave to look into.
     */
    fun list(context: Context, path: String?, result: MethodChannel.Result) {
        workers.execute {
            val said = try {
                filesIn(context, File(path ?: ""))
            } catch (e: Exception) {
                mapOf("problem" to "noAccess")
            }
            main.post { result.success(said) }
        }
    }

    private fun filesIn(context: Context, folder: File): Map<String, Any> {
        if (!folder.isDirectory) return mapOf("problem" to "gone")
        val names = ArrayList<String>()
        val bytes = ArrayList<Long>()
        val modified = ArrayList<Long>()
        var complete = true
        val docId = docIdOf(folder.path)
        val tree = if (docId == null) null else treeFor(context, docId)
        if (tree != null && docId != null) {
            val resolver = context.contentResolver
            fun look(parent: String, prefix: String, depth: Int) {
                val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parent)
                val folders = ArrayList<Pair<String, String>>()
                val cursor = resolver.query(
                    children,
                    arrayOf(
                        Document.COLUMN_DOCUMENT_ID,
                        Document.COLUMN_DISPLAY_NAME,
                        Document.COLUMN_MIME_TYPE,
                        Document.COLUMN_SIZE,
                        Document.COLUMN_LAST_MODIFIED,
                    ),
                    null,
                    null,
                    null,
                ) ?: throw IOException("no answer")
                cursor.use { c ->
                    while (c.moveToNext()) {
                        val name = c.getString(1) ?: continue
                        if (name.isEmpty() || name.startsWith(".")) continue
                        if (c.getString(2) == Document.MIME_TYPE_DIR) {
                            folders.add(c.getString(0) to "$prefix$name/")
                        } else {
                            names.add("$prefix$name")
                            bytes.add(if (c.isNull(3)) 0L else c.getLong(3))
                            modified.add(if (c.isNull(4)) 0L else c.getLong(4))
                        }
                    }
                }
                if (depth >= MAX_DEPTH) return
                for ((id, inside) in folders) {
                    try {
                        look(id, inside, depth + 1)
                    } catch (e: Exception) {
                        complete = false
                    }
                }
            }
            try {
                look(docId, "", 0)
            } catch (e: SecurityException) {
                return mapOf("problem" to "noAccess")
            }
        } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            // An old Android shows the app every file by its path.
            fun look(dir: File, prefix: String, depth: Int): Boolean {
                val entries = dir.listFiles() ?: return false
                for (entry in entries) {
                    val name = entry.name
                    if (name.isEmpty() || name.startsWith(".")) continue
                    if (entry.isDirectory) {
                        if (depth < MAX_DEPTH && !look(entry, "$prefix$name/", depth + 1)) {
                            complete = false
                        }
                    } else if (entry.isFile) {
                        names.add("$prefix$name")
                        bytes.add(entry.length())
                        modified.add(entry.lastModified())
                    }
                }
                return true
            }
            if (!look(folder, "", 0)) return mapOf("problem" to "noAccess")
        } else {
            return mapOf("problem" to "noAccess")
        }
        return mapOf(
            "names" to names,
            "bytes" to bytes.toLongArray(),
            "modified" to modified.toLongArray(),
            "complete" to complete,
        )
    }

    /**
     * A small picture of the document at [uri], or of the file at [path]
     * that the app reads through a folder the user gave: a JPEG at most
     * [side] wide and high, or `null`. Android's own part makes it.
     */
    fun picture(context: Context, uri: String?, path: String?, side: Int): ByteArray? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || side <= 0) return null
        val address = try {
            if (uri != null) {
                Uri.parse(uri)
            } else {
                val docId = docIdOf(path ?: return null) ?: return null
                val tree = treeFor(context, docId) ?: return null
                DocumentsContract.buildDocumentUriUsingTree(tree, docId)
            }
        } catch (e: Exception) {
            return null
        }
        return try {
            val made = context.contentResolver.loadThumbnail(address, Size(side, side), null)
            val out = java.io.ByteArrayOutputStream()
            made.compress(Bitmap.CompressFormat.JPEG, 85, out)
            made.recycle()
            out.toByteArray()
        } catch (e: Exception) {
            null
        } catch (e: OutOfMemoryError) {
            null
        }
    }

    /**
     * The address of the file at [path] in a folder the user gave, for
     * another app to be let read it; `null` when it lies in none.
     */
    fun addressOf(context: Context, path: String): Uri? {
        val docId = docIdOf(path) ?: return null
        val tree = treeFor(context, docId) ?: return null
        return DocumentsContract.buildDocumentUriUsingTree(tree, docId)
    }

    /**
     * The folder the user gave that holds the document [docId]: one
     * picked since the app started, else one that was kept.
     */
    private fun treeFor(context: Context, docId: String): Uri? {
        fun holds(tree: Uri): Boolean {
            if (tree.authority != STORAGE) return false
            val id = try {
                DocumentsContract.getTreeDocumentId(tree)
            } catch (e: Exception) {
                return false
            }
            return covers(id, docId)
        }
        for (tree in picked.reversed()) if (holds(tree)) return tree
        return try {
            context.contentResolver.persistedUriPermissions
                .filter { it.isReadPermission }
                .map { it.uri }
                .firstOrNull(::holds)
        } catch (e: Exception) {
            null
        }
    }

    /** Whether the folder [tree] is the document [docId] or holds it. */
    private fun covers(tree: String, docId: String): Boolean =
        docId == tree || docId.startsWith(if (tree.endsWith(":")) tree else "$tree/")

    /**
     * [path] as the phone's storage names it: `primary:Download/Trip` in
     * the built-in storage, `1A2B-3C4D:Trip` on a card; `null` outside
     * the shared storage.
     */
    private fun docIdOf(path: String): String? {
        if (path.split('/').contains("..")) return null
        val primary = Environment.getExternalStorageDirectory().path
        if (path == primary) return "primary:"
        if (path.startsWith("$primary/")) {
            return "primary:" + path.substring(primary.length + 1).trimEnd('/')
        }
        val parts = path.removePrefix("/storage/").split("/", limit = 2)
        if (!path.startsWith("/storage/") || parts[0].isEmpty() || parts[0] == "emulated") {
            return null
        }
        return parts[0] + ":" + (parts.getOrNull(1) ?: "").trimEnd('/')
    }
}
