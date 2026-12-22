package dev.screensync.screensync

import android.content.Context
import android.graphics.Bitmap
import android.media.ThumbnailUtils
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/**
 * The small picture of a file where files are listed. Of a film the app
 * saved itself: one of its frames; the phone's own media service reads the
 * file, not the app. Of a document the user picked, and of a file in a
 * folder the user gave the app, a photo as well as a film: the one
 * Android makes, since the app cannot read those by their paths
 * ([Documents.picture]). Of anything else there is none: a photo of its
 * own the app reads itself, and Android makes a PDF's page only inside
 * the app that asks, which is no place for files from the internet that
 * nobody opened.
 */
object Pictures {
    private val main = Handler(Looper.getMainLooper())
    private val makers = Executors.newFixedThreadPool(3)

    /** Answers with the bytes of a JPEG at most [side] wide and high, or `null`. */
    fun make(
        context: Context,
        uri: String?,
        path: String?,
        side: Int,
        result: MethodChannel.Result,
    ) {
        val file = if (path == null) null else File(path)
        val type = if (file == null) null else {
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase())
        }
        val shown = type?.startsWith("video/") == true || type?.startsWith("image/") == true
        if (side <= 0 || (uri == null && (file == null || !shown))) {
            result.success(null)
            return
        }
        makers.execute {
            val bytes = try {
                if (uri != null) {
                    Documents.picture(context, uri, null, side)
                } else if (file != null && file.canRead() && own(file)) {
                    // A photo of its own the app reads itself.
                    if (type?.startsWith("video/") == true) frame(file, side)?.let(::jpeg) else null
                } else {
                    Documents.picture(context, null, path, side)
                }
            } catch (e: Exception) {
                // No film after all, or one this phone cannot read.
                null
            } catch (e: OutOfMemoryError) {
                null
            }
            main.post { result.success(bytes) }
        }
    }

    /** Whether the app can open [file] by its path: one it saved itself. */
    private fun own(file: File): Boolean = try {
        java.io.FileInputStream(file).close()
        true
    } catch (e: Exception) {
        false
    }

    private fun frame(file: File, side: Int): Bitmap? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ThumbnailUtils.createVideoThumbnail(file, Size(side, side), null)
        } else {
            @Suppress("DEPRECATION")
            ThumbnailUtils.createVideoThumbnail(
                file.path,
                MediaStore.Video.Thumbnails.MINI_KIND,
            )
        }

    private fun jpeg(frame: Bitmap): ByteArray {
        val out = ByteArrayOutputStream()
        frame.compress(Bitmap.CompressFormat.JPEG, 85, out)
        frame.recycle()
        return out.toByteArray()
    }
}
