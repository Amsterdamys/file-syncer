package dev.screensync.screensync

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Parcelable

/**
 * Where Android's share sheet hands things to the app: files of any kind,
 * one or many, and text. It has no screen of its own. It passes what it
 * was handed on to [MainActivity], in the app's own task, with the leave
 * to read it, and ends at once: so the app is never a second time on the
 * screen inside the task of the app that shared, and its one engine has
 * one screen.
 */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Made again by Android after the app was ended, or opened from
        // the recent apps: that share was handed on already.
        val again = savedInstanceState != null ||
            (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        if (!again) {
            try {
                handOn(intent)
            } catch (e: Exception) {
                // What cannot be handed on is not shared; the app does
                // not end over another app's intent.
            }
        }
        finish()
    }

    private fun handOn(from: Intent) {
        if (from.action != Intent.ACTION_SEND && from.action != Intent.ACTION_SEND_MULTIPLE) return
        val uris = LinkedHashSet<Uri>()
        val texts = mutableListOf<String>()
        try {
            @Suppress("DEPRECATION")
            when (val stream = from.extras?.get(Intent.EXTRA_STREAM)) {
                is Uri -> uris.add(stream)
                is List<*> -> stream.filterIsInstance<Uri>().forEach { uris.add(it) }
                is Array<*> -> stream.filterIsInstance<Uri>().forEach { uris.add(it) }
            }
            @Suppress("DEPRECATION")
            when (val text = from.extras?.get(Intent.EXTRA_TEXT)) {
                is CharSequence -> texts.add(text.toString())
                is List<*> -> text.filterIsInstance<CharSequence>().forEach { texts.add(it.toString()) }
                is Array<*> -> text.filterIsInstance<CharSequence>().forEach { texts.add(it.toString()) }
            }
        } catch (e: Exception) {
            // Extras this app cannot read (another app's own classes).
        }
        val clip = from.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) {
                val item = clip.getItemAt(i)
                item.uri?.let { uris.add(it) }
                // Some apps put the text only here.
                if (texts.isEmpty() && uris.isEmpty()) {
                    item.text?.toString()?.takeIf { it.isNotBlank() }?.let { texts.add(it) }
                }
            }
        }
        if (uris.isEmpty() && texts.isEmpty()) return
        // The intent the launcher opens the app with, and the share in its
        // extras: Android then knows the task it makes as the app's one
        // task, and the recent apps show the app once, however it was
        // started.
        val on = Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addCategory(Intent.CATEGORY_LAUNCHER)
            putParcelableArrayListExtra(MainActivity.SHARE_URIS, ArrayList<Parcelable>(uris))
            // A text beside files is their caption: the files are what is
            // sent. No more of a text than goes through between two
            // screens.
            if (uris.isEmpty()) {
                putExtra(MainActivity.SHARE_TEXT, texts.joinToString("\n").take(MAX_TEXT))
            }
        }
        // Into the app's own task: one that is open comes forward as it
        // is, and hears of the share (onNewIntent).
        val flags = Intent.FLAG_ACTIVITY_NEW_TASK
        val readable = uris.filter { it.scheme == "content" }
        if (readable.isNotEmpty()) {
            // The leave to read what was shared ends with this screen:
            // it is passed on with the intent.
            val passed = ClipData.newRawUri(null, readable.first())
            readable.drop(1).forEach { passed.addItem(ClipData.Item(it)) }
            on.clipData = passed
            on.flags = flags or Intent.FLAG_GRANT_READ_URI_PERMISSION
            try {
                startActivity(on)
                return
            } catch (e: SecurityException) {
                // Leave that this app was not given cannot be passed on;
                // what anyone may read still can be read.
                on.clipData = null
            }
        }
        on.flags = flags
        startActivity(on)
    }

    private companion object {
        /** Sixteen bits a character: well under what an intent may carry. */
        const val MAX_TEXT = 100_000
    }
}
