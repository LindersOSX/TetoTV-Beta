package dev.animetv.anime_tv.aniyomi

import com.googlecode.d2j.*
import com.googlecode.d2j.reader.DexFileReader
import com.googlecode.d2j.reader.Op
import com.googlecode.d2j.visitors.*
import java.io.File
import java.util.zip.ZipFile

/** Read original DEX allocation types before the converter widens optimized
 * marker subclasses. Facts are restricted to unambiguous straight-line
 * new/initialize/store flows; branch labels discard register knowledge. */
internal class DesktopDexAllocationEvidence {
    data class Init(val owner: String, val descriptor: String)
    data class Allocation(val type: String, var init: Init? = null)
    private data class FieldKey(val method: String, val field: String)
    private val stores = hashMapOf<FieldKey, MutableSet<Pair<String, Init>>>()
    private val initialized = hashMapOf<String, MutableSet<Pair<String, Init>>>()
    private val selfCalls = hashMapOf<String, MutableSet<Init>>()
    private val methodOwners = hashMapOf<String, String>()
    private val parents = hashMapOf<String, String>()
    private val declared = hashMapOf<String, MutableSet<String>>()
    private val access = hashMapOf<String, Int>()
    fun field(method: String, field: String): Pair<String, Init>? = stores[FieldKey(method, field)]?.singleOrNull()
    fun allocation(method: String, widenedType: String, descriptor: String): Pair<String, Init>? = initialized[method]
        ?.filter { (type, init) -> init.descriptor == descriptor && (init.owner == widenedType || type == widenedType || parents[type] == widenedType) }
        ?.singleOrNull()
    private fun skippedParents(method: String): List<String>? {
        val init = selfCalls[method]?.singleOrNull() ?: return null
        val owner = methodOwners[method] ?: return null
        if (init.owner == owner) return emptyList()
        var current = parents[owner] ?: return null
        val skipped = arrayListOf<String>()
        while (current != init.owner) {
            if (skipped.size >= 32 || current in skipped || init.descriptor in declared[current].orEmpty()) return null
            skipped += current
            current = parents[current] ?: return null
        }
        return skipped
    }
    fun thisInitializer(method: String): Init? {
        val init = selfCalls[method]?.singleOrNull() ?: return null
        val owner = methodOwners[method] ?: return null
        val skipped = skippedParents(method) ?: return null
        return if (init.owner == owner || skipped.isEmpty()) init else Init(parents.getValue(owner), init.descriptor)
    }
    private val restored by lazy {
        val result = hashMapOf<String, MutableSet<Init>>()
        initialized.values.flatten().forEach { (type, init) ->
            if (parents[type] == init.owner && init.descriptor !in declared[type].orEmpty() && (access[type] ?: 0) and 0x600 == 0)
                result.getOrPut(type, ::hashSetOf).add(init)
        }
        selfCalls.forEach { (method, calls) ->
            val init = calls.singleOrNull() ?: return@forEach
            skippedParents(method)?.forEach { type -> result.getOrPut(type, ::hashSetOf).add(Init(parents.getValue(type), init.descriptor)) }
        }
        result
    }
    fun erasedInitializers(type: String): Set<Init> = restored[type].orEmpty()

    companion object {
        private fun internal(type: String) = type.removePrefix("L").removeSuffix(";")
        fun read(apk: File): DesktopDexAllocationEvidence {
            val facts = DesktopDexAllocationEvidence()
            ZipFile(apk).use { zip ->
                zip.entries().asSequence().filter { it.name.matches(Regex("classes([2-9][0-9]*)?\\.dex")) }.forEach { entry ->
                    require(entry.size in 1..AniyomiPolicy.MAX_DEX_BYTES.toLong())
                    val bytes = zip.getInputStream(entry).use { it.readNBytes(entry.size.toInt() + 1) }
                    require(bytes.size.toLong() == entry.size)
                    DexFileReader(bytes).accept(object : DexFileVisitor() {
                        override fun visit(flags: Int, name: String, parent: String?, interfaces: Array<out String>?): DexClassVisitor {
                            val owner = internal(name)
                            facts.access[owner] = flags
                            parent?.let { facts.parents[owner] = internal(it) }
                            return object : DexClassVisitor() {
                                override fun visitMethod(access: Int, method: Method): DexMethodVisitor {
                                    if (method.name == "<init>") facts.declared.getOrPut(owner, ::hashSetOf).add(method.desc)
                                    val methodKey = "$owner.${method.name}${method.desc}"
                                    facts.methodOwners[methodKey] = owner
                                    return object : DexMethodVisitor() {
                                        override fun visitCode(): DexCodeVisitor = object : DexCodeVisitor() {
                                            val registers = hashMapOf<Int, Allocation>()
                                            var thisRegister = -1
                                            var thisIntact = true
                                            fun forget(register: Int) { registers.remove(register); if (register == thisRegister) thisIntact = false }
                                            override fun visitRegister(total: Int) {
                                                if (access and 0x8 == 0) thisRegister = total - 1 - method.parameterTypes.sumOf { if (it == "J" || it == "D") 2 else 1 }
                                            }
                                            override fun visitLabel(label: DexLabel) { registers.clear() }
                                            override fun visitJumpStmt(op: Op, a: Int, b: Int, label: DexLabel) { registers.clear() }
                                            override fun visitPackedSwitchStmt(op: Op, a: Int, first: Int, labels: Array<out DexLabel>) { registers.clear() }
                                            override fun visitSparseSwitchStmt(op: Op, a: Int, cases: IntArray, labels: Array<out DexLabel>) { registers.clear() }
                                            override fun visitConstStmt(op: Op, a: Int, value: Any?) { forget(a) }
                                            override fun visitStmt1R(op: Op, a: Int) { if (op.name.startsWith("MOVE_RESULT") || op == Op.MOVE_EXCEPTION) forget(a) }
                                            override fun visitStmt3R(op: Op, a: Int, b: Int, c: Int) { forget(a) }
                                            override fun visitStmt2R1N(op: Op, a: Int, b: Int, value: Int) { forget(a) }
                                            override fun visitStmt2R(op: Op, a: Int, b: Int) {
                                                if (op.name.startsWith("MOVE_OBJECT")) {
                                                    if (a == thisRegister && a != b) thisIntact = false
                                                    registers[b]?.let { registers[a] = it } ?: registers.remove(a)
                                                } else forget(a)
                                            }
                                            override fun visitTypeStmt(op: Op, a: Int, b: Int, type: String) {
                                                if (op == Op.NEW_INSTANCE) { forget(a); registers[a] = Allocation(internal(type)) }
                                                else if (op != Op.CHECK_CAST) forget(a)
                                            }
                                            override fun visitMethodStmt(op: Op, args: IntArray, target: Method) {
                                                if (target.name == "<init>" && op.name.startsWith("INVOKE_DIRECT") && args.isNotEmpty()) {
                                                    if (method.name == "<init>" && args[0] == thisRegister && thisIntact)
                                                        facts.selfCalls.getOrPut(methodKey, ::hashSetOf).add(Init(internal(target.owner), target.desc))
                                                    registers[args[0]]?.let { allocation ->
                                                        val init = Init(internal(target.owner), target.desc)
                                                        allocation.init = init
                                                        require(facts.initialized.size < 32768)
                                                        facts.initialized.getOrPut(methodKey, ::hashSetOf).add(allocation.type to init)
                                                    }
                                                }
                                            }
                                            override fun visitFieldStmt(op: Op, a: Int, b: Int, field: Field) {
                                                if (op == Op.IPUT_OBJECT || op == Op.SPUT_OBJECT) {
                                                    val allocation = registers[a] ?: return
                                                    val init = allocation.init ?: return
                                                    val key = FieldKey(methodKey, "${internal(field.owner)}.${field.name}:${field.type}")
                                                    require(facts.stores.size < 32768)
                                                    facts.stores.getOrPut(key, ::hashSetOf).add(allocation.type to init)
                                                } else if (op.name.startsWith("IGET") || op.name.startsWith("SGET")) forget(a)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }, DexFileReader.SKIP_DEBUG or DexFileReader.SKIP_ANNOTATION or DexFileReader.SKIP_FIELD_CONSTANT)
                }
            }
            return facts
        }
    }
}
