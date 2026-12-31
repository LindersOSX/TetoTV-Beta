package dev.animetv.anime_tv.aniyomi

import android.content.Context
import android.os.Build

/** Host-only backup interface; never invokes an extension or installs an OS app. */
object SettingsExtensionTransfer {
    fun export(context: Context): String = if (Build.VERSION.SDK_INT < 26) "[]"
        else AniyomiApkStore(context.applicationContext).exportForSettings()
    fun prepare(context: Context, entries: String): String =
        AniyomiApkStore(context.applicationContext).prepareSettingsImport(entries)
    fun commit(context: Context, token: String) =
        AniyomiApkStore(context.applicationContext).commitSettingsImport(token)
    fun discard(context: Context, token: String) =
        AniyomiApkStore(context.applicationContext).discardSettingsImport(token)
}
