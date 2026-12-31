package dev.animetv.anime_tv

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import java.io.File
import java.util.UUID

/** Supported self-update API only. No root, shell commands or auto-clicking. */
internal object TestApkSelfUpdater {
    private const val STORE = "test_apk_install"
    private const val SESSION = "session"
    private const val TOKEN = "token"
    private const val STATUS = "status"

    fun status(context: Context): String =
        context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            .getString(STATUS, "idle") ?: "idle"

    // Called on the bounded platform worker, only after MainActivity has checked
    // the app-owned file, package, signature, version and device compatibility.
    @Synchronized
    fun commit(context: Context, file: File): String {
        check(Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
        val store = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
        val installer = context.packageManager.packageInstaller
        val previous = store.getInt(SESSION, -1)
        check(previous < 0 || installer.getSessionInfo(previous) == null) {
            "An APK installation is already pending."
        }
        val params = PackageInstaller.SessionParams(
            PackageInstaller.SessionParams.MODE_FULL_INSTALL,
        ).apply {
            setAppPackageName(context.packageName)
            setSize(file.length())
            setInstallReason(PackageManager.INSTALL_REASON_USER)
            setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                setPackageSource(PackageInstaller.PACKAGE_SOURCE_DOWNLOADED_FILE)
            }
        }
        val sessionId = installer.createSession(params)
        val token = UUID.randomUUID().toString()
        try {
            installer.openSession(sessionId).use { session ->
                file.inputStream().use { input ->
                    session.openWrite("base.apk", 0, file.length()).use { output ->
                        input.copyTo(output)
                        session.fsync(output)
                    }
                }
                check(store.edit().putInt(SESSION, sessionId).putString(TOKEN, token)
                    .putString(STATUS, "pending").commit())
                val callback = Intent(context, TestApkInstallReceiver::class.java).apply {
                    action = context.packageName + ".TEST_APK_RESULT"
                    data = Uri.parse("tetotv-install://result/$token")
                }
                val sender = PendingIntent.getBroadcast(
                    context, sessionId, callback,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
                ).intentSender
                session.commit(sender)
            }
            return "committed"
        } catch (error: Exception) {
            runCatching { installer.abandonSession(sessionId) }
            store.edit().remove(SESSION).remove(TOKEN).putString(STATUS, "failed").commit()
            throw error
        }
    }

    fun receive(context: Context, intent: Intent) {
        val store = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
        val token = store.getString(TOKEN, null) ?: return
        if (!TestApkInstallCallbackPolicy.accepts(
            packageName = context.packageName,
            expectedSessionId = store.getInt(SESSION, -2),
            expectedToken = token,
            action = intent.action,
            data = intent.dataString,
            sessionId = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1),
        )) return
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                // Android owns this decision. Never suppress, click through,
                // or report success when the OS requires installation consent.
                @Suppress("DEPRECATION")
                val confirmation = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                if (confirmation == null) {
                    runCatching {
                        context.packageManager.packageInstaller.abandonSession(
                            store.getInt(SESSION, -1),
                        )
                    }
                    finish(context, "failed")
                    return
                }
                store.edit().putString(STATUS, "confirmation").commit()
                try {
                    confirmation.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(confirmation)
                } catch (_: Exception) {
                    runCatching {
                        context.packageManager.packageInstaller.abandonSession(
                            store.getInt(SESSION, -1),
                        )
                    }
                    finish(context, "failed")
                }
            }
            PackageInstaller.STATUS_SUCCESS -> finish(context, "installed")
            else -> finish(context, "failed")
        }
    }

    private fun finish(context: Context, status: String) {
        context.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit()
            .remove(SESSION).remove(TOKEN).putString(STATUS, status).commit()
    }
}

/** Explicit mutable PendingIntent target; not callable by other applications. */
class TestApkInstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        TestApkSelfUpdater.receive(context, intent)
    }
}
