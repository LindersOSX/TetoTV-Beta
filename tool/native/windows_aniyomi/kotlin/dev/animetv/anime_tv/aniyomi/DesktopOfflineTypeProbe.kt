package dev.animetv.anime_tv.aniyomi

/** Offline developer probe only. Never enabled by the app/controller protocol.
 * Records class symbols, not provider exception messages, URLs or stack data. */
internal object DesktopOfflineTypeProbe {
    var enabled = false
    private val failures = linkedSetOf<String>()
    val headers = org.json.JSONArray()
    fun headers(root: java.nio.file.Path, names: org.json.JSONArray?) {
        if (!enabled || names == null) return
        for (index in 0 until minOf(8, names.length())) {
            val name = names.getString(index)
            if (!name.matches(Regex("[A-Za-z_$][A-Za-z0-9_$./]*")) || name.contains("..")) continue
            val path = root.resolve(name.replace('.', '/') + ".class").normalize()
            if (!path.startsWith(root) || !java.nio.file.Files.isRegularFile(path)) continue
            val node = org.objectweb.asm.tree.ClassNode()
            org.objectweb.asm.ClassReader(java.nio.file.Files.readAllBytes(path)).accept(node, org.objectweb.asm.ClassReader.SKIP_CODE)
            headers.put(org.json.JSONObject().put("name", node.name).put("parent", node.superName)
                .put("methods", org.json.JSONArray(node.methods.take(24).map { it.name + it.desc }))
                .put("fields", org.json.JSONArray(node.fields.take(24).map { it.name + ":" + it.desc })))
        }
    }
    fun record(kind: String, symbol: String) {
        if (enabled && failures.size < 24 && symbol.length <= 512 &&
            Regex("[A-Za-z_$][A-Za-z0-9_$./]*(\\[\\])*").matches(symbol)) failures += "$kind:$symbol"
    }
    fun values() = failures.toList()
    fun verify(type: Class<*>) {
        if (!enabled) return
        try { type.declaredConstructors } catch (failure: VerifyError) {
            // JVM verifier locations/reasons describe bytecode, not live
            // exception arguments or provider messages. Offline probe only.
            val lines = failure.message.orEmpty().lineSequence().take(12).toList()
            for ((index, line) in lines.withIndex()) {
                if (line.trim() in setOf("Location:", "Reason:") && index + 1 < lines.size) {
                    val value = lines[index + 1].trim().take(512)
                    if (value.matches(Regex("[A-Za-z0-9_.$;()/<>\\[\\] @:',=-]+"))) failures += "verifier:$value"
                }
            }
            throw failure
        }
    }
}
