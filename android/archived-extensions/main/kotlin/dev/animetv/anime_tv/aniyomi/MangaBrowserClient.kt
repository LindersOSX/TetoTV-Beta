package dev.animetv.anime_tv.aniyomi

import android.content.*
import android.os.*
import java.util.concurrent.Executor
import java.util.concurrent.atomic.AtomicBoolean
import org.json.JSONObject

/** Host lease owns binding, HTTP budget, cancellation, and the final result validation. */
internal class MangaBrowserClient(
    private val context: Context,
    private val spec: JSONObject,
    private val deadline: Long,
    private val executor: Executor,
    private val checkAllowed: () -> Unit,
    private val broker: AniyomiHttpBroker,
    private val complete: (JSONObject) -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private val closed = AtomicBoolean(false)
    private var bound = false
    private var remote: IBinder? = null
    private val callback = object : Binder() {
        override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
            require(Binder.getCallingUid() == Process.myUid())
            AniyomiWire.checkParcel(data, MangaBrowserWire.DESCRIPTOR,
                if (code == MangaBrowserWire.COMPLETE) AniyomiPolicy.MAX_REPLY_BYTES else AniyomiPolicy.MAX_REQUEST_BYTES)
            return when (code) {
                MangaBrowserWire.COMPLETE -> {
                    val response = AniyomiWire.readJson(data, AniyomiPolicy.MAX_REPLY_BYTES)
                    require(data.dataAvail() == 0)
                    if (!closed.get()) complete(response)
                    true
                }
                MangaBrowserWire.HTTP -> {
                    val response = try {
                        check(!closed.get()); checkAllowed()
                        val input = AniyomiWire.readJson(data, AniyomiPolicy.MAX_REQUEST_BYTES)
                        require(data.dataAvail() == 0)
                        // Revalidate even though the service already applied the recipe policy.
                        val raw = JSONObject().put("url", input.getString("url")).put("method", input.optString("method", "GET"))
                            .put("headers", input.optJSONObject("headers") ?: JSONObject())
                            .put("body", String(android.util.Base64.decode(input.optString("bodyBase64", ""), 0), Charsets.UTF_8))
                        broker.execute(AllMangaBrowserPolicy.networkRequest(spec, raw))
                    } catch (error: Exception) { AniyomiHttpReply(broker.failure(error)) }
                    response.use { if (reply != null) it.writeTo(reply) }
                    true
                }
                else -> false
            }
        }
    }
    private val death = IBinder.DeathRecipient { fail("manga_browser_unavailable") }
    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
            if (closed.get()) return
            if (service == null) { fail("manga_browser_unavailable"); return }
            remote = service
            executor.execute {
                try {
                    checkAllowed(); check(!closed.get())
                    service.linkToDeath(death, 0)
                    MangaBrowserWire.call(service, MangaBrowserWire.START) {
                        it.writeLong(deadline); it.writeString(spec.toString()); it.writeStrongBinder(callback)
                    }.recycle()
                } catch (_: Exception) { fail("manga_browser_unavailable") }
            }
        }
        override fun onServiceDisconnected(name: ComponentName?) = fail("manga_browser_unavailable")
        override fun onBindingDied(name: ComponentName?) = fail("manga_browser_unavailable")
        override fun onNullBinding(name: ComponentName?) = fail("manga_browser_unavailable")
    }
    fun start() {
        main.post {
            if (closed.get()) return@post
            try {
                checkAllowed()
                bound = context.bindService(Intent(context, MangaBrowserService::class.java), connection, Context.BIND_AUTO_CREATE)
                if (!bound) fail("manga_browser_unavailable")
            } catch (_: Exception) { fail("manga_browser_unavailable") }
        }
    }
    private fun fail(code: String) { if (!closed.get()) complete(AniyomiWire.error(code)) }
    fun close() {
        if (!closed.compareAndSet(false, true)) return
        broker.cancel()
        main.post {
            remote?.let { binder ->
                runCatching { binder.unlinkToDeath(death, 0) }
                val parcel = Parcel.obtain()
                try {
                    parcel.writeInterfaceToken(MangaBrowserWire.DESCRIPTOR)
                    binder.transact(MangaBrowserWire.CANCEL, parcel, null, IBinder.FLAG_ONEWAY)
                } catch (_: Exception) { /* Already disconnected. */ }
                finally { parcel.recycle() }
            }
            if (bound) runCatching { context.unbindService(connection) }
            bound = false; remote = null
        }
    }
}
