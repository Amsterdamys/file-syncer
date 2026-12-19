package dev.screensync.screensync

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
 * The small picture of a film where files are listed: one of its frames.
 * The phone's own media service reads the file, not the app. Of anything
 * else there is none: a photo the app reads itself, and Android makes a
 * PDF's page only inside the app that asks, which is no place for files
 * from the internet that nobody opened.
 */
object Pictures {
    private val main = Handler(Looper.getMainLooper())
    private val makers = Executors.newFixedThreadPool(3)

    /** Answers with the bytes of a JPEG at most [side] wide and high, or `null`. */
    fun make(path: String?, side: Int, result: MethodChannel.Result) {
        val file = if (path == null) null else File(path)
        val type = if (file == null) null else {
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase())
        }
        if (file == null || side <= 0 || type?.startsWith("video/") != true) {
            result.success(null)
            return
        }
        makers.execute {
            val bytes = try {
                frame(file, side)?.let(::jpeg)
            } catch (e: Exception) {
                // No film after all, or one this phone cannot read.
                null
            } catch (e: OutOfMemoryError) {
                null
            }
            main.post { result.success(bytes) }
        }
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
