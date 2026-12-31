package dev.animetv.anime_tv.aniyomi

import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Opcodes
import org.objectweb.asm.Type
import org.objectweb.asm.tree.AbstractInsnNode
import org.objectweb.asm.tree.ClassNode
import org.objectweb.asm.tree.MethodInsnNode
import org.objectweb.asm.tree.TypeInsnNode
import org.objectweb.asm.tree.FrameNode
import org.objectweb.asm.tree.FieldInsnNode
import org.objectweb.asm.tree.MethodNode
import org.objectweb.asm.tree.analysis.Analyzer
import org.objectweb.asm.tree.analysis.SourceInterpreter
import org.objectweb.asm.tree.analysis.SourceValue
import java.nio.file.Path
import java.nio.file.Files

/** Resolve converter allocation/constructor type conflicts only for a receiver
 * proven to originate from one NEW, using actual hierarchy and declared
 * constructor headers. Original DEX evidence can restore only an erased,
 * direct-super pass-through initializer; arbitrary constructor logic is never
 * invented and verification is not weakened. Some DEX conversions widen NEW
 * to a superclass despite the original allocation naming the real subclass. */
internal object DesktopConstructorRepair {
    fun repair(bytes: ByteArray, classesRoot: Path, evidence: DesktopDexAllocationEvidence = DesktopDexAllocationEvidence()): ByteArray {
        val node = ClassNode(); ClassReader(bytes).accept(node, 0)
        val hierarchy = Hierarchy(classesRoot, evidence)
        var changed = false
        for (init in evidence.erasedInitializers(node.name)) {
            if (node.superName != init.owner || node.methods.any { it.name == "<init>" && it.desc == init.descriptor }) continue
            require(hierarchy.constructor(init.owner, init.descriptor))
            val method = MethodNode(Opcodes.ACC_PUBLIC or Opcodes.ACC_SYNTHETIC, "<init>", init.descriptor, null, null)
            method.visitCode(); method.visitVarInsn(Opcodes.ALOAD, 0)
            var slot = 1
            for (argument in Type.getArgumentTypes(init.descriptor)) {
                method.visitVarInsn(argument.getOpcode(Opcodes.ILOAD), slot); slot += argument.size
            }
            method.visitMethodInsn(Opcodes.INVOKESPECIAL, init.owner, "<init>", init.descriptor, false)
            method.visitInsn(Opcodes.RETURN); method.visitMaxs(0, slot); method.visitEnd()
            node.methods.add(method); changed = true
        }
        for (method in node.methods) {
            if (method.instructions.size() == 0 || method.instructions.size() > 100000) continue
            // DEX invoke-static does not carry the JVM's class/interface
            // constant-pool tag. Restore that tag from actual class headers.
            for (insn in method.instructions) {
                if (insn !is MethodInsnNode) continue
                val isInterface = runCatching { hierarchy.isInterface(insn.owner) }.getOrNull() ?: continue
                if (insn.itf != isInterface) { insn.itf = isInterface; changed = true }
                if (isInterface && insn.opcode == Opcodes.INVOKEVIRTUAL) { insn.opcode = Opcodes.INVOKEINTERFACE; changed = true }
            }
            val thisMarker = org.objectweb.asm.tree.InsnNode(Opcodes.NOP)
            val interpreter = object : SourceInterpreter(Opcodes.ASM9) {
                override fun copyOperation(insn: AbstractInsnNode, value: SourceValue) = value
                override fun newParameterValue(isInstanceMethod: Boolean, local: Int, type: Type): SourceValue {
                    val value = super.newParameterValue(isInstanceMethod, local, type)
                    return if (isInstanceMethod && local == 0) SourceValue(value.size, thisMarker) else value
                }
            }
            val frames = runCatching { Analyzer(interpreter).analyzeAndComputeMaxs(node.name, method) }.getOrNull() ?: continue
            val initializers = hashMapOf<TypeInsnNode, MethodInsnNode>()
            for ((index, insn) in method.instructions.toArray().withIndex()) {
                if (insn !is MethodInsnNode || insn.opcode != Opcodes.INVOKESPECIAL || insn.name != "<init>") continue
                val frame = frames[index] ?: continue
                val receiver = frame.stackSize - Type.getArgumentTypes(insn.desc).size - 1
                if (receiver < 0) continue
                if (frame.getStack(receiver).insns.singleOrNull() === thisMarker) {
                    val original = evidence.thisInitializer("${node.name}.${method.name}${method.desc}")
                    if (original != null && original.descriptor == insn.desc && original.owner in setOf(node.name, node.superName) && hierarchy.constructor(original.owner, original.descriptor) && original.owner != insn.owner) {
                        insn.owner = original.owner; changed = true
                    }
                    continue
                }
                val origin = frame.getStack(receiver).insns.singleOrNull() as? TypeInsnNode ?: continue
                if (origin.opcode == Opcodes.NEW) initializers[origin] = insn
                val original = evidence.allocation("${node.name}.${method.name}${method.desc}", origin.desc, insn.desc)
                if (origin.opcode == Opcodes.NEW && original != null && original.first != origin.desc &&
                    runCatching { hierarchy.subtype(original.first, origin.desc) && hierarchy.constructor(original.first, insn.desc) }.getOrDefault(false)) {
                    origin.desc = original.first; insn.owner = original.first; changed = true
                }
                if (origin.opcode == Opcodes.NEW && insn.owner != origin.desc) {
                    if (runCatching { hierarchy.subtype(insn.owner, origin.desc) && hierarchy.constructor(insn.owner, insn.desc) }.getOrDefault(false)) {
                        origin.desc = insn.owner; changed = true
                    } else if (runCatching { hierarchy.subtype(origin.desc, insn.owner) && hierarchy.constructor(origin.desc, insn.desc) }.getOrDefault(false)) {
                        insn.owner = origin.desc; changed = true
                    }
                }
            }
            for ((index, insn) in method.instructions.toArray().withIndex()) {
                if (insn !is FieldInsnNode || insn.opcode !in setOf(Opcodes.PUTFIELD, Opcodes.PUTSTATIC)) continue
                val original = evidence.field("${node.name}.${method.name}${method.desc}", "${insn.owner}.${insn.name}:${insn.desc}") ?: continue
                val frame = frames[index] ?: continue
                if (frame.stackSize < 1) continue
                val allocation = frame.getStack(frame.stackSize - 1).insns.singleOrNull() as? TypeInsnNode ?: continue
                val constructor = initializers[allocation] ?: continue
                val (actual, init) = original
                if (allocation.desc == actual || constructor.desc != init.descriptor) continue
                if (!runCatching { hierarchy.subtype(actual, allocation.desc) && hierarchy.constructor(actual, init.descriptor) }.getOrDefault(false)) continue
                allocation.desc = actual; constructor.owner = actual; changed = true
            }
        }
        // Newer DEX versions can produce Java 7+ class versions without any
        // stack-map frames. Rebuild those required frames using class headers,
        // never Class.forName()/initializers from the not-yet-approved loader.
        val needsFrames = node.version >= Opcodes.V1_7 && node.methods.any { method ->
            method.instructions.size() > 0 && method.instructions.none { it is FrameNode }
        }
        if (!changed && !needsFrames) return bytes
        return object : ClassWriter(if (needsFrames) COMPUTE_FRAMES or COMPUTE_MAXS else 0) {
            override fun getCommonSuperClass(left: String, right: String): String = hierarchy.common(left, right)
        }.also { node.accept(it) }.toByteArray()
    }

    private class Hierarchy(private val root: Path, private val evidence: DesktopDexAllocationEvidence) {
        private class MissingHeader : RuntimeException()
        private data class Info(val parent: String?, val interfaces: List<String>, val isInterface: Boolean, val constructors: Set<String>)
        private val cache = hashMapOf<String, Info>()
        fun isInterface(name: String) = info(name).isInterface
        fun subtype(child: String, parent: String) = assignable(parent, child)
        fun constructor(owner: String, descriptor: String) = descriptor in info(owner).constructors
        private fun info(name: String): Info = cache.getOrPut(name) {
            require(name.length <= 512 && !name.startsWith('/') && name.split('/').none { it == ".." } && '\\' !in name && ':' !in name)
            if (name.startsWith('[')) Info("java/lang/Object", listOf("java/lang/Cloneable", "java/io/Serializable"), false, emptySet())
            else {
                val path = root.resolve("$name.class").normalize()
                require(path.startsWith(root))
                val reader = if (Files.isRegularFile(path)) {
                    require(Files.size(path) <= 4*1024*1024)
                    ClassReader(Files.readAllBytes(path))
                } else {
                    val stream = javaClass.classLoader.getResourceAsStream("$name.class")
                        ?: run { DesktopOfflineTypeProbe.record("frameTypeMissing", name); throw MissingHeader() }
                    stream.use { ClassReader(it) }
                }
                val constructors = hashSetOf<String>()
                reader.accept(object : org.objectweb.asm.ClassVisitor(Opcodes.ASM9) {
                    override fun visitMethod(access: Int, name: String, descriptor: String, signature: String?, exceptions: Array<out String>?): org.objectweb.asm.MethodVisitor? {
                        if (name == "<init>") constructors += descriptor
                        return null
                    }
                }, ClassReader.SKIP_CODE or ClassReader.SKIP_DEBUG or ClassReader.SKIP_FRAMES)
                constructors.addAll(evidence.erasedInitializers(name).filter { it.owner == reader.superName }.map { it.descriptor })
                Info(reader.superName, reader.interfaces.toList(), reader.access and Opcodes.ACC_INTERFACE != 0, constructors)
            }
        }
        private fun assignable(target: String, source: String): Boolean {
            if (target.startsWith('[')) {
                if (!source.startsWith('[')) return false
                val to = target.substring(1); val from = source.substring(1)
                if (!reference(to) || !reference(from)) return to == from
                return assignable(component(to), component(from))
            }
            val pending = java.util.ArrayDeque<String>(); val seen = hashSetOf<String>(); pending += source
            while (pending.isNotEmpty()) {
                val name = pending.removeFirst()
                if (name == target || target == "java/lang/Object") return true
                if (!seen.add(name)) continue
                require(seen.size <= 256)
                val value = info(name)
                value.parent?.let { pending += it }; value.interfaces.forEach { pending += it }
            }
            return false
        }
        fun common(left: String, right: String): String {
            if (left == right) return left
            if (left.startsWith('[') && right.startsWith('[')) {
                val a = left.substring(1); val b = right.substring(1)
                if (!reference(a) || !reference(b)) return "java/lang/Object"
                val merged = common(component(a), component(b))
                return "[" + if (merged.startsWith('[')) merged else "L$merged;"
            }
            return try { knownCommon(left, right) } catch (_: MissingHeader) {
                // Object is a proven supertype of every reference, not a guessed
                // Android hierarchy. Keep optional absent classes unlinked;
                // JVM verification still rejects insufficiently precise frames.
                "java/lang/Object"
            }
        }
        private fun reference(descriptor: String) = descriptor.startsWith('[') || descriptor.startsWith('L')
        private fun component(descriptor: String) = if (descriptor.startsWith('L')) descriptor.substring(1, descriptor.length - 1) else descriptor
        private fun knownCommon(left: String, right: String): String {
            if (assignable(left, right)) return left
            if (assignable(right, left)) return right
            if (info(left).isInterface || info(right).isInterface) return "java/lang/Object"
            var current = left
            repeat(256) {
                current = info(current).parent ?: return "java/lang/Object"
                if (assignable(current, right)) return current
            }
            throw UnsupportedOperationException("frame_hierarchy_limit")
        }
    }
}
