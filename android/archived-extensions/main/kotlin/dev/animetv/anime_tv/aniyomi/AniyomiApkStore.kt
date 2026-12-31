package dev.animetv.anime_tv.aniyomi

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Base64
import com.android.apksig.ApkVerifier
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.UUID
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import org.json.JSONArray
import org.json.JSONObject

/** Trusted host only. No class loading, application contexts or writable files cross into the worker. */
internal class AniyomiApkStore(private val context: Context) {
    private val snapshots = AniyomiSnapshotStorage(
        File(context.noBackupFilesDir, "aniyomi-verified"),
        File(context.codeCacheDir, "aniyomi-verified"),
    )
    private val root = snapshots.root
    private val preferences = context.getSharedPreferences("aniyomi_native_approvals_v1", Context.MODE_PRIVATE)
    private val inspections = linkedMapOf<String, JSONObject>()

    @Synchronized fun inspect(path: String, kind: String): JSONObject {
        check(Build.VERSION.SDK_INT >= 26) { "android_26_required" }
        val source = File(path).canonicalFile
        require(listOf(context.cacheDir.canonicalFile, context.filesDir.canonicalFile).any {
            source.toPath().startsWith(it.toPath()) && source != it
        } && source.isFile && source.length() in 1..AniyomiPolicy.MAX_APK_BYTES.toLong()) { "invalid_import_file" }
        require(inspections.size < 8 && preferences.all.size < 32) { "extension_limit_reached" }
        val temporary = File.createTempFile("inspect-", ".apk", root)
        try {
            FileOutputStream(temporary).use { output ->
                check(temporary.setReadOnly()) { "readonly_apk_required" }
                source.inputStream().use { input ->
                    val buffer = ByteArray(32 * 1024)
                    var total = 0L
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        total += count
                        require(total <= AniyomiPolicy.MAX_APK_BYTES) { "apk_too_large" }
                        output.write(buffer, 0, count)
                    }
                }
                output.fd.sync()
            }
            val identity = verify(temporary, kind)
            val snapshot = File(root, identity.getString("apkSha256") + ".apk")
            if (snapshot.exists()) {
                require(sha256(snapshot) == identity.getString("apkSha256")) { "snapshot_integrity_failed" }
            } else {
                check(temporary.renameTo(snapshot)) { "snapshot_storage_failed" }
            }
            val inspectionId = UUID.randomUUID().toString()
            inspections[inspectionId] = identity
            return JSONObject(identity.toString()).put("inspectionId", inspectionId)
        } finally {
            // Only this operation's own temporary file is removed; approved snapshots are retained.
            if (temporary.exists()) temporary.delete()
        }
    }

    @Synchronized fun approve(inspectionId: String, checkAccess: () -> Unit): JSONObject {
        val approved = inspections.remove(inspectionId) ?: throw IllegalArgumentException("inspection_expired")
        val current = verify(snapshot(approved), approved.getString("kind"))
        require(sameIdentity(approved, current)) { "identity_changed" }
        val extensionId = current.getString("extensionId")
        val previous = preferences.getString(extensionId, null)?.let(::JSONObject)
        if (previous != null) {
            require(previous.getString("certificateSha256") == current.getString("certificateSha256")) {
                "signer_change_requires_revocation"
            }
            require(current.getLong("versionCode") >= previous.getLong("versionCode")) { "version_downgrade" }
        }
        // Shares the revoke monitor: either this commit precedes its clear, or revocation
        // removes the inspection token before approve can start. Recheck generation here too.
        checkAccess()
        check(preferences.edit().putString(extensionId, current.toString()).commit()) { "approval_storage_failed" }
        return current
    }

    @Synchronized fun approved(extensionId: String): Pair<JSONObject, File> {
        val stored = preferences.getString(extensionId, null)?.let(::JSONObject)
            ?: throw IllegalArgumentException("extension_not_approved")
        val file = snapshot(stored)
        // Reverify actual bytes and signer on every invocation, including after process restart.
        val current = verify(file, stored.getString("kind"))
        // Approvals created before local-proxy capability inspection are
        // upgraded only after the immutable APK, signer and every legacy
        // identity field have been reverified. The freshly inspected value is
        // then persisted before any extension code may execute.
        val persisted = if (!stored.has(LOCAL_PROXY_IDENTITY_FIELD)) {
            require(sameLegacyIdentity(stored, current)) { "approved_identity_changed" }
            check(preferences.edit().putString(extensionId, current.toString()).commit()) {
                "approval_storage_failed"
            }
            current
        } else {
            stored
        }
        require(sameIdentity(persisted, current)) { "approved_identity_changed" }
        return current to file
    }

    @Synchronized fun listApproved(): List<JSONObject> = preferences.all.values.mapNotNull {
        runCatching { JSONObject(it as String) }.getOrNull()
    }

    @Synchronized fun clearInspections() { inspections.clear() }

    /** Explicit owner backup: immutable bytes and identity, never worker state. */
    @Synchronized fun exportForSettings(): String {
        val ids = preferences.all.keys.sorted()
        val result = JSONArray()
        var total = 0L
        for (id in ids) {
            val (identity, file) = approved(id)
            total += file.length()
            require(total <= TRANSFER_APK_BYTES) { "extension_backup_too_large" }
            result.put(JSONObject().put("identity", identity)
                .put("apk", Base64.encodeToString(file.readBytes(), Base64.NO_WRAP)))
        }
        require(ids == preferences.all.keys.sorted()) { "extension_backup_changed" }
        return result.toString()
    }

    /** Verification and staging only. No imported code can execute yet. */
    @Synchronized fun prepareSettingsImport(text: String): String {
        check(Build.VERSION.SDK_INT >= 26) { "android_26_required" }
        require(text.length <= 14 * 1024 * 1024) { "extension_backup_too_large" }
        val entries = JSONArray(text)
        require(entries.length() in 1..32) { "extension_limit_reached" }
        val verified = JSONArray()
        val ids = mutableSetOf<String>()
        var total = 0L
        for (index in 0 until entries.length()) {
            val entry = entries.getJSONObject(index)
            require(entry.length() == 2) { "invalid_extension_backup" }
            val expected = entry.getJSONObject("identity")
            val encoded = entry.getString("apk")
            require(encoded.length <= TRANSFER_APK_BYTES * 4 / 3 + 4) { "extension_backup_too_large" }
            val bytes = Base64.decode(encoded, Base64.NO_WRAP)
            total += bytes.size
            require(bytes.isNotEmpty() && total <= TRANSFER_APK_BYTES) { "extension_backup_too_large" }
            val hash = digest(bytes)
            require(hash == expected.getString("apkSha256")) { "snapshot_integrity_failed" }
            val file = snapshots.resolveForImport(hash)
            if (!file.exists()) {
                val temporary = File.createTempFile("transfer-", ".apk", root)
                try {
                    FileOutputStream(temporary).use { output ->
                        check(temporary.setReadOnly()) { "readonly_apk_required" }
                        output.write(bytes)
                        output.fd.sync()
                    }
                    require(sameIdentity(expected, verify(temporary, expected.getString("kind")))) { "identity_changed" }
                    check(temporary.renameTo(file)) { "snapshot_storage_failed" }
                } finally { if (temporary.exists()) temporary.delete() }
            }
            val current = verify(file, expected.getString("kind"))
            require(sameIdentity(expected, current) && ids.add(current.getString("extensionId"))) { "identity_changed" }
            checkImportedIdentity(current)
            verified.put(current)
        }
        require((preferences.all.keys + ids).toSet().size <= 32) { "extension_limit_reached" }
        val token = UUID.randomUUID().toString().replace("-", "")
        val journal = transferJournal(token)
        FileOutputStream(journal).use { output ->
            output.write(verified.toString().toByteArray(Charsets.UTF_8))
            output.fd.sync()
        }
        return token
    }

    /** Called after the settings DB commits, before account/extension startup.
     * Re-verify everything, then atomically restore only these approvals. */
    @Synchronized fun commitSettingsImport(token: String) {
        val journal = transferJournal(token)
        require(journal.isFile && journal.length() in 1..262144) { "invalid_extension_backup" }
        val identities = JSONArray(journal.readText())
        require(identities.length() in 1..32) { "extension_limit_reached" }
        val validated = mutableListOf<JSONObject>()
        val ids = mutableSetOf<String>()
        for (index in 0 until identities.length()) {
            val expected = identities.getJSONObject(index)
            val current = verify(snapshot(expected), expected.getString("kind"))
            require(sameIdentity(expected, current) && ids.add(current.getString("extensionId"))) { "identity_changed" }
            checkImportedIdentity(current)
            validated.add(current)
        }
        require((preferences.all.keys + ids).toSet().size <= 32) { "extension_limit_reached" }
        val edit = preferences.edit()
        validated.forEach { edit.putString(it.getString("extensionId"), it.toString()) }
        check(edit.commit()) { "approval_storage_failed" }
        // Leave the journal until Dart's restart-recovery marker is cleared.
        // Retrying after process death is safe and does not downgrade trust.
    }

    @Synchronized fun discardSettingsImport(token: String) {
        val journal = transferJournal(token)
        if (journal.exists()) check(journal.delete()) { "approval_storage_failed" }
    }

    private fun checkImportedIdentity(current: JSONObject) {
        val previous = preferences.getString(current.getString("extensionId"), null)?.let(::JSONObject) ?: return
        require(previous.getString("certificateSha256") == current.getString("certificateSha256")) { "signer_change_requires_revocation" }
        require(current.getLong("versionCode") >= previous.getLong("versionCode")) { "version_downgrade" }
    }

    private fun transferJournal(token: String): File {
        require(Regex("[a-f0-9]{32}").matches(token)) { "invalid_extension_backup" }
        return File(root, "settings-transfer-$token.json").canonicalFile.also {
            require(it.parentFile == root) { "invalid_extension_backup" }
        }
    }

    @Synchronized fun revoke(extensionId: String?) {
        inspections.clear()
        val edit = preferences.edit()
        if (extensionId == null) edit.clear() else edit.remove(extensionId)
        check(edit.commit()) { "revocation_storage_failed" }
    }

    private fun snapshot(identity: JSONObject): File {
        return snapshots.resolve(identity.getString("apkSha256"))
    }

    @Suppress("DEPRECATION")
    private fun verify(file: File, kind: String): JSONObject {
        require(file.length() in 1..AniyomiPolicy.MAX_APK_BYTES.toLong()) { "invalid_apk_size" }
        val verified = ApkVerifier.Builder(file).setMinCheckedPlatformVersion(26).build().verify()
        require(verified.isVerified && verified.signerCertificates.size == 1) { "apk_signature_invalid_or_multisigner" }
        val certificate = digest(verified.signerCertificates.single().encoded)
        val info = context.packageManager.getPackageArchiveInfo(
            file.absolutePath,
            PackageManager.GET_META_DATA or PackageManager.GET_CONFIGURATIONS,
        ) ?: throw IllegalArgumentException("apk_manifest_invalid")
        val packageName = info.packageName
        val version = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
        val hash = sha256(file)
        require(AniyomiPolicy.validIdentity(packageName, version, hash, certificate)) { "invalid_apk_identity" }
        val feature = when (kind) {
            "anime" -> "tachiyomi.animeextension"
            "manga" -> "tachiyomi.extension"
            else -> throw IllegalArgumentException("invalid_kind")
        }
        require(info.reqFeatures?.any { it.name == feature } == true) { "extension_feature_missing" }
        val versionName = info.versionName ?: throw IllegalArgumentException("version_missing")
        val declaredLibrary = if (kind == "anime") {
            info.applicationInfo?.metaData?.get("aniyomix.extensionLib")?.toString()
        } else {
            null
        }
        val api = AniyomiPolicy.apiVersion(kind, versionName, declaredLibrary)
        val classValue = info.applicationInfo?.metaData?.getString("$feature.class")
            ?: throw IllegalArgumentException("extension_class_missing")
        val classes = classValue.split(';').map { if (it.startsWith('.')) packageName + it else it }
        require(classes.size in 1..16 && classes.all {
            AniyomiPolicy.validEntrypoint(packageName, kind, api, it)
        }) { "extension_class_invalid" }
        var dexSignals = AniyomiDexLocalProxyDetector.Signals()
        ZipFile(file).use { zip ->
            val entries = zip.entries()
            var count = 0
            var dexBytes = 0L
            var dexCount = 0
            while (entries.hasMoreElements()) {
                val entry = entries.nextElement()
                require(++count <= 4096) { "apk_entry_limit" }
                require(!entry.name.startsWith("lib/") && !entry.name.endsWith(".so")) { "native_code_unsupported" }
                if (entry.name.matches(Regex("classes([2-9][0-9]*)?\\.dex"))) {
                    require(entry.size > 0) { "invalid_dex" }
                    dexCount++
                    dexBytes += entry.size
                    require(dexCount <= 8 && dexBytes <= AniyomiPolicy.MAX_DEX_BYTES) { "dex_limit" }
                    val inspected = AniyomiDexLocalProxyDetector.inspect(readDexBytes(zip, entry))
                        ?: throw IllegalArgumentException("invalid_dex")
                    dexSignals = dexSignals.merge(inspected)
                }
            }
            require(dexCount > 0 && (Build.VERSION.SDK_INT >= 27 || dexCount == 1)) { "unsupported_dex_layout" }
        }
        return JSONObject().put("extensionId", "aniyomi:$kind:$packageName")
            .put("kind", kind).put("packageName", packageName).put("versionCode", version)
            .put("versionName", versionName).put("apkSha256", hash).put("certificateSha256", certificate)
            .put("apiVersion", api).put("classNames", JSONArray(classes))
            .put(LOCAL_PROXY_IDENTITY_FIELD, dexSignals.requiresLocalProxy)
    }

    private fun sameIdentity(a: JSONObject, b: JSONObject): Boolean = listOf(
        "extensionId", "packageName", "versionCode", "apkSha256", "certificateSha256", "kind", "apiVersion", "classNames",
        LOCAL_PROXY_IDENTITY_FIELD,
    ).all { a.get(it).toString() == b.get(it).toString() }

    private fun sameLegacyIdentity(a: JSONObject, b: JSONObject): Boolean = listOf(
        "extensionId", "packageName", "versionCode", "apkSha256", "certificateSha256", "kind", "apiVersion", "classNames",
    ).all { a.get(it).toString() == b.get(it).toString() }

    private fun readDexBytes(zip: ZipFile, entry: ZipEntry): ByteArray {
        require(entry.size in 1..AniyomiPolicy.MAX_DEX_BYTES.toLong() && entry.size <= Int.MAX_VALUE) {
            "invalid_dex"
        }
        val bytes = ByteArray(entry.size.toInt())
        zip.getInputStream(entry).use { input ->
            var offset = 0
            while (offset < bytes.size) {
                val count = input.read(bytes, offset, bytes.size - offset)
                require(count > 0) { "invalid_dex" }
                offset += count
            }
            require(input.read() == -1) { "invalid_dex" }
        }
        return bytes
    }

    companion object {
        private const val TRANSFER_APK_BYTES = 8 * 1024 * 1024
        const val LOCAL_PROXY_IDENTITY_FIELD = "requiresLocalProxy"
        fun digest(bytes: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(bytes)
            .joinToString("") { "%02x".format(it.toInt() and 255) }
        fun sha256(file: File): String = file.inputStream().use { input ->
            val digest = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(32 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
            digest.digest().joinToString("") { "%02x".format(it.toInt() and 255) }
        }
    }
}
