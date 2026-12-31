package dev.animetv.anime_tv

/**
 * The reported Android 17 Andarium virtual device crashes in the pinned
 * engine's Impeller Vulkan render-pass/clipping path before app setup finishes.
 * Select hardware-accelerated Skia/OpenGL before Flutter initializes. Do not
 * infer a renderer workaround for all Android 17 phones or all emulators.
 * Related engine stack: https://github.com/flutter/flutter/issues/180063
 */
internal object FlutterRendererCompatibility {
    fun needsOpenGlFallback(sdk: Int, manufacturer: String, model: String): Boolean =
        sdk == 37 &&
            manufacturer.trim().equals("Kernarium", ignoreCase = true) &&
            model.trim().equals("Andarium Virtual Device", ignoreCase = true)

    fun shellArguments(
        original: List<String>,
        sdk: Int,
        manufacturer: String,
        model: String,
    ): List<String> {
        if (!needsOpenGlFallback(sdk, manufacturer, model)) return original.toList()
        // FlutterShellArgs is a set, not an ordered override list. Never leave
        // conflicting true/false flags whose winning value depends on iteration.
        return original.filterNot {
            it == "--enable-impeller" || it.startsWith("--enable-impeller=") ||
                it.startsWith("--impeller-backend=")
        } + "--enable-impeller=false"
    }
}
