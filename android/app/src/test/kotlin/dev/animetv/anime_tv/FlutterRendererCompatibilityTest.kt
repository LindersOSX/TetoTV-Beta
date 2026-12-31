package dev.animetv.anime_tv

import io.flutter.embedding.engine.FlutterShellArgs
import io.flutter.embedding.engine.FlutterEngineFlags
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FlutterRendererCompatibilityTest {
    @Test
    fun `reported Android 17 virtual device selects the compatibility backend`() {
        assertTrue(FlutterRendererCompatibility.needsOpenGlFallback(37, "Kernarium", "Andarium Virtual Device"))
        assertTrue(FlutterRendererCompatibility.needsOpenGlFallback(37, " kernarium ", " andarium virtual device "))
    }

    @Test
    fun `unreported physical virtual and future OS profiles retain Flutter defaults`() {
        for (sdk in listOf(24, 28, 29, 30, 31, 34, 35, 36, 38)) {
            assertFalse(FlutterRendererCompatibility.needsOpenGlFallback(sdk, "Kernarium", "Andarium Virtual Device"))
        }
        for ((manufacturer, model) in listOf(
            "Google" to "Pixel 10", "samsung" to "SM-S938B", "Amazon" to "AFTKRT",
            "SkyworthDigital" to "GO710FR", "Google" to "sdk_gphone64_arm64",
            "Kernarium" to "Unreported Device", "Other" to "Andarium Virtual Device",
            "" to "", "Kernarium fake" to "Andarium Virtual Device",
        )) {
            assertFalse(FlutterRendererCompatibility.needsOpenGlFallback(37, manufacturer, model))
        }
    }

    @Test
    fun `compatibility args remove conflicting flags and retain unrelated options`() {
        val input = listOf(
            "--trace-startup", "--enable-impeller=true", "--enable-impeller=false",
            "--enable-impeller", "--impeller-backend=vulkan", "--dart-entrypoint-args=fixture",
        )
        val result = FlutterRendererCompatibility.shellArguments(input, 37, "Kernarium", "Andarium Virtual Device")
        assertEquals(listOf("--trace-startup", "--dart-entrypoint-args=fixture", "--enable-impeller=false"), result)
        assertEquals(6, input.size)
        assertFalse(result.contains("--enable-software-rendering"))
        assertFalse(result.contains("--impeller-backend=opengles"))
    }

    @Test
    fun `normal renderer args are unchanged and inputs are not mutated`() {
        val original = mutableListOf("--trace-startup", "--enable-impeller=true")
        val result = FlutterRendererCompatibility.shellArguments(original, 37, "Google", "Pixel 10")
        assertEquals(original, result)
        original.clear()
        assertEquals(2, result.size)
    }

    @Test
    fun `pinned Flutter shell accepts the release-compatible disable flag`() {
        val engineFlag = FlutterEngineFlags.ALL_FLAGS.single { it.engineArgument == "--enable-impeller=" }
        assertTrue(engineFlag.allowedInRelease)
        val result = FlutterShellArgs(FlutterRendererCompatibility.shellArguments(
            listOf(FlutterShellArgs.ARG_ENABLE_IMPELLER), 37, "Kernarium", "Andarium Virtual Device",
        )).toArray().toList()
        assertEquals(listOf(FlutterShellArgs.ARG_DISABLE_IMPELLER), result)
        assertEquals("--enable-impeller=false", result.single())
    }

    @Test
    fun `activity applies policy through the engine bootstrap hook not a global manifest toggle`() {
        fun source(path: String): String = generateSequence(File(System.getProperty("user.dir") ?: ".")) { it.parentFile }
            .take(7).flatMap { directory -> sequenceOf(
                File(directory, "src/$path"), File(directory, "app/src/$path"), File(directory, "android/app/src/$path"),
            ) }.first(File::isFile).readText()
        val activity = source("main/kotlin/dev/animetv/anime_tv/MainActivity.kt")
        val hook = activity.substringAfter("override fun getFlutterShellArgs()").substringBefore("override fun onNewIntent")
        assertTrue(hook.contains("FlutterRendererCompatibility.shellArguments("))
        assertTrue(hook.contains("super.getFlutterShellArgs().toArray().toList()"))
        assertTrue(hook.contains("Build.VERSION.SDK_INT"))
        assertTrue(hook.contains("Build.MANUFACTURER"))
        assertTrue(hook.contains("Build.MODEL"))
        val manifest = source("main/AndroidManifest.xml")
        assertFalse(manifest.contains("EnableImpeller"))
        assertTrue(manifest.contains("android:hardwareAccelerated=\"true\""))
    }
}
