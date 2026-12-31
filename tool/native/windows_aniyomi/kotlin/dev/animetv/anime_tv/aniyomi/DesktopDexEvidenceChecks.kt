package dev.animetv.anime_tv.aniyomi

import com.googlecode.d2j.Field
import com.googlecode.d2j.Method
import com.googlecode.d2j.dex.writer.DexFileWriter
import com.googlecode.d2j.reader.Op
import java.nio.file.Files
import java.nio.file.Path
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Opcodes

/** Trusted generated DEX/JVM fixtures for allocation and erased-super evidence.
 * No community source code or network is involved in this self-test. */
internal object DesktopDexEvidenceChecks {
    fun run(root: Path) {
        val files = listOf("TetoErasedMap.class", "TetoErasedFactory.class", "TetoErasedParent.class", "TetoErasedChild.class", "allocation-fixture.apk")
        try {
            val dex = DexFileWriter()
            dex.visit(1, "LTetoErasedMap;", "Ljava/util/LinkedHashMap;", emptyArray()).visitEnd()
            dex.visit(1, "LTetoErasedParent;", "Ljava/lang/Object;", emptyArray()).visitEnd()
            val factory = dex.visit(1, "LTetoErasedFactory;", "Ljava/lang/Object;", emptyArray())
            val field = Field("LTetoErasedFactory;", "value", "LTetoErasedMap;")
            factory.visitField(9, field, null).visitEnd()
            factory.visitMethod(8, Method("LTetoErasedFactory;", "<clinit>", emptyArray(), "V")).apply {
                visitCode().apply {
                    visitRegister(1); visitTypeStmt(Op.NEW_INSTANCE, 0, 0, "LTetoErasedMap;")
                    visitMethodStmt(Op.INVOKE_DIRECT, intArrayOf(0), Method("Ljava/util/LinkedHashMap;", "<init>", emptyArray(), "V"))
                    visitFieldStmt(Op.SPUT_OBJECT, 0, 0, field); visitStmt0R(Op.RETURN_VOID); visitEnd()
                }; visitEnd()
            }
            factory.visitEnd()
            val child = dex.visit(1, "LTetoErasedChild;", "LTetoErasedParent;", emptyArray())
            child.visitMethod(1, Method("LTetoErasedChild;", "<init>", emptyArray(), "V")).apply {
                visitCode().apply {
                    visitRegister(1)
                    visitMethodStmt(Op.INVOKE_DIRECT, intArrayOf(0), Method("Ljava/lang/Object;", "<init>", emptyArray(), "V"))
                    visitStmt0R(Op.RETURN_VOID); visitEnd()
                }; visitEnd()
            }
            child.visitEnd(); dex.visitEnd()
            val archive = root.resolve("allocation-fixture.apk")
            ZipOutputStream(Files.newOutputStream(archive)).use { zip ->
                zip.putNextEntry(ZipEntry("classes.dex")); zip.write(dex.toByteArray()); zip.closeEntry()
            }
            fun type(name: String, parent: String, body: ClassWriter.() -> Unit = {}) {
                val writer = ClassWriter(ClassWriter.COMPUTE_MAXS)
                writer.visit(Opcodes.V1_8, Opcodes.ACC_PUBLIC, name, null, parent, null)
                writer.body(); writer.visitEnd(); Files.write(root.resolve("$name.class"), writer.toByteArray())
            }
            type("TetoErasedMap", "java/util/LinkedHashMap")
            type("TetoErasedParent", "java/lang/Object")
            type("TetoErasedFactory", "java/lang/Object") {
                visitField(9, "value", "LTetoErasedMap;", null, null).visitEnd()
                visitMethod(8, "<clinit>", "()V", null, null).apply {
                    visitCode(); visitTypeInsn(Opcodes.NEW, "java/util/LinkedHashMap"); visitInsn(Opcodes.DUP)
                    visitMethodInsn(Opcodes.INVOKESPECIAL, "java/util/LinkedHashMap", "<init>", "()V", false)
                    visitFieldInsn(Opcodes.PUTSTATIC, "TetoErasedFactory", "value", "LTetoErasedMap;")
                    visitInsn(Opcodes.RETURN); visitMaxs(0, 0); visitEnd()
                }
            }
            type("TetoErasedChild", "TetoErasedParent") {
                visitMethod(1, "<init>", "()V", null, null).apply {
                    visitCode(); visitVarInsn(Opcodes.ALOAD, 0)
                    visitMethodInsn(Opcodes.INVOKESPECIAL, "java/lang/Object", "<init>", "()V", false)
                    visitInsn(Opcodes.RETURN); visitMaxs(0, 0); visitEnd()
                }
            }
            val evidence = DesktopDexAllocationEvidence.read(archive.toFile())
            require(evidence.erasedInitializers("TetoErasedMap").size == 1)
            require(evidence.erasedInitializers("TetoErasedParent").size == 1)
            val loader = DesktopApkClassLoader(root, javaClass.classLoader, evidence)
            val value = loader.loadClass("TetoErasedFactory").getField("value").get(null)
            require(value is LinkedHashMap<*, *> && value.javaClass.name == "TetoErasedMap")
            require(loader.loadClass("TetoErasedChild").getDeclaredConstructor().newInstance().javaClass.superclass.name == "TetoErasedParent")
            // Without original DEX proof the malformed allocation stays rejected.
            require(runCatching { DesktopApkClassLoader(root, javaClass.classLoader).loadClass("TetoErasedFactory").getField("value").get(null) }.isFailure)
        } finally { files.forEach { Files.deleteIfExists(root.resolve(it)) } }
    }
}
