package dev.animetv.anime_tv.aniyomi

import java.nio.file.Files
import java.nio.file.Path

/** Normalize only a requested class. Unused Android UI/browser helpers in an
 * APK must not prevent its independent HTTP source from being discovered.
 * All reads/conversion/verification remain inside the same AppContainer. */
internal class DesktopApkClassLoader(private val root: Path, parent: ClassLoader, private val evidence: DesktopDexAllocationEvidence = DesktopDexAllocationEvidence()) : ClassLoader(parent) {
    override fun loadClass(name: String, resolve: Boolean): Class<*> = try {
        super.loadClass(name, resolve)
    } catch (failure: Throwable) {
        DesktopOfflineTypeProbe.record(failure.javaClass.simpleName, name)
        throw failure
    }
    override fun findClass(name: String): Class<*> {
        if (!Regex("[A-Za-z_$][A-Za-z0-9_$]*(\\.[A-Za-z_$][A-Za-z0-9_$]*)*").matches(name) || name.length > 512) {
            throw ClassNotFoundException()
        }
        val path = root.resolve(name.replace('.', '/') + ".class").normalize()
        if (!path.startsWith(root) || !Files.isRegularFile(path) || Files.isSymbolicLink(path)) throw ClassNotFoundException(name)
        require(Files.size(path) in 1..4L*1024*1024)
        val bytes = DesktopConstructorRepair.repair(Files.readAllBytes(path), root, evidence)
        return defineClass(name, bytes, 0, bytes.size).also { DesktopOfflineTypeProbe.verify(it) }
    }
}
