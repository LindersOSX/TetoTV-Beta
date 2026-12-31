package android.content

import java.io.File

/** Compile-time adapter for the two shared trusted torrent-core files only.
 * This is not an Android runtime and must never be used to load APK code. */
class Context(val cacheDir: File) {
    val applicationContext: Context get() = this
}
