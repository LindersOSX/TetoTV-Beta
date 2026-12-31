package dev.animetv.anime_tv.aniyomi

import android.app.Instrumentation
import java.io.File
import org.json.JSONArray
import org.json.JSONObject

/** Fixture-only checks; no repositories contacted and no extension code run. */
internal object SettingsExtensionTransferInstrumentation {
    fun run(instrumentation: Instrumentation) {
        val context = instrumentation.targetContext
        val store = AniyomiApkStore(context)
        store.revoke(null)
        try {
            val fixture = File(context.cacheDir, "settings-transfer-fixture.apk")
            instrumentation.context.assets.open("aniyomi-fixture-anime.apk").use { input ->
                fixture.outputStream().use(input::copyTo)
            }
            val identity = store.inspect(fixture.absolutePath, "anime")
            store.approve(identity.getString("inspectionId")) {}
            val exported = store.exportForSettings()
            val original = JSONArray(exported).getJSONObject(0)
            val id = original.getJSONObject("identity").getString("extensionId")
            val token = store.prepareSettingsImport(exported)
            store.revoke(null)
            check(runCatching { store.approved(id) }.isFailure)
            store.commitSettingsImport(token)
            check(store.approved(id).first.getString("apkSha256") == original.getJSONObject("identity").getString("apkSha256"))
            store.commitSettingsImport(token)
            store.discardSettingsImport(token)
            for (field in listOf("certificateSha256", "apkSha256")) {
                val tampered = JSONObject(original.toString())
                tampered.getJSONObject("identity").put(field, "0".repeat(64))
                check(runCatching { store.prepareSettingsImport(JSONArray().put(tampered).toString()) }.isFailure)
            }
            val tamperedBytes = JSONObject(original.toString()).put("apk", "AQIDBA==")
            check(runCatching { store.prepareSettingsImport(JSONArray().put(tamperedBytes).toString()) }.isFailure)
            check(runCatching { store.commitSettingsImport("../../anything") }.isFailure)
            check(runCatching { store.prepareSettingsImport(JSONArray().put(original).put(original).toString()) }.isFailure)
        } finally { store.revoke(null) }
    }
}
