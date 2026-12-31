package dev.animetv.anime_tv.aniyomi

import dev.animetv.anime_tv.aniyomi.compat.AniyomiBrokerInvalidResponse
import dev.animetv.anime_tv.aniyomi.compat.AniyomiBrokerNetworkFailure
import dev.animetv.anime_tv.aniyomi.compat.AniyomiBrokerUnsupportedCapability
import org.json.JSONObject
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.PipedInputStream
import java.io.PipedOutputStream
import java.util.concurrent.Callable
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/** First-party framed messages only, run by --build-self-test. No APK or network. */
internal object DesktopWorkerBrokerChecks {
    fun run() {
        Fixture().use { fixture ->
            val first = fixture.request("first")
            val firstFrame = fixture.read()
            fixture.checkRequest(firstFrame, 1, "first")
            val second = fixture.request("second")
            fixture.awaitQueued(second)
            // While the first reply is withheld no second frame may even be
            // admitted. A frame-write-only lock does not satisfy this check.
            require(fixture.pendingOutput() == 0)
            fixture.respond(firstFrame)
            require(first.result.get(3, TimeUnit.SECONDS) == "first")
            val secondFrame = fixture.read()
            fixture.checkRequest(secondFrame, 2, "second")
            fixture.respond(secondFrame)
            require(second.result.get(3, TimeUnit.SECONDS) == "second")

            val active = fixture.request("active")
            val activeFrame = fixture.read()
            fixture.checkRequest(activeFrame, 3, "active")
            val waiting = fixture.request("waiting")
            fixture.awaitQueued(waiting)
            require(fixture.pendingOutput() == 0)
            // Terminal emission cannot hang behind an outstanding HTTP read.
            fixture.finish().get(3, TimeUnit.SECONDS)
            require(fixture.read().getString("type") == "result")
            fixture.respond(activeFrame)
            require(active.result.get(3, TimeUnit.SECONDS) == "active")
            require(failure(waiting) is AniyomiBrokerNetworkFailure)
            require(fixture.pendingOutput() == 0)
        }
        Fixture().use { fixture ->
            val request = fixture.request("wrong-id")
            val frame = fixture.read()
            fixture.respond(frame, frame.getInt("id") + 1)
            require(failure(request) is AniyomiBrokerInvalidResponse)
            // A misframed transport must not consume any subsequent frame.
            require(failure(fixture.request("after-corruption")) is AniyomiBrokerInvalidResponse)
            require(fixture.pendingOutput() == 0)
        }
        Fixture().use { fixture ->
            repeat(AniyomiPolicy.MAX_HTTP_REQUESTS) { index ->
                val label = "call-$index"
                val request = fixture.request(label)
                val frame = fixture.read()
                fixture.checkRequest(frame, index + 1, label)
                fixture.respond(frame)
                require(request.result.get(3, TimeUnit.SECONDS) == label)
            }
            val denied = failure(fixture.request("over-budget"))
            require(denied is AniyomiBrokerUnsupportedCapability && denied.brokerContext.reason == "http_request_limit")
            require(fixture.pendingOutput() == 0)
        }
    }

    private fun failure(request: Pending): Throwable = try {
        request.result.get(3, TimeUnit.SECONDS)
        error("Expected worker pipe request failure")
    } catch (error: ExecutionException) {
        requireNotNull(error.cause)
    }

    private data class Pending(val thread: AtomicReference<Thread>, val result: Future<String>)

    private class Fixture : AutoCloseable {
        // The exact production framed protocol runs over bounded in-memory
        // pipes. Thread-pool workers stay alive between frame writes.
        private val workerRead = PipedInputStream(8192)
        private val workerWrite = PipedOutputStream()
        private val hostRead = PipedInputStream(workerWrite, 8192)
        private val hostWrite = PipedOutputStream(workerRead)
        private val workerInput = DataInputStream(workerRead)
        private val workerOutput = DataOutputStream(workerWrite)
        private val hostInput = DataInputStream(hostRead)
        private val hostOutput = DataOutputStream(hostWrite)
        private val exchange = DesktopWorkerBrokerExchange(workerInput, workerOutput)
        private val workers = Executors.newFixedThreadPool(4) { action ->
            Thread(action, "first-party-broker-check").apply { isDaemon = true }
        }

        fun request(label: String): Pending {
            val thread = AtomicReference<Thread>()
            val started = CountDownLatch(1)
            val result = workers.submit(Callable {
                thread.set(Thread.currentThread())
                started.countDown()
                exchange.request(JSONObject().put("label", label)).getString("label")
            })
            require(started.await(3, TimeUnit.SECONDS))
            return Pending(thread, result)
        }

        fun read(): JSONObject = workers.submit(Callable {
            DesktopWorkerFrames.read(hostInput, AniyomiPolicy.MAX_REPLY_BYTES)
        }).get(3, TimeUnit.SECONDS)

        fun checkRequest(frame: JSONObject, id: Int, label: String) {
            require(frame.getString("type") == "http" && frame.getInt("id") == id)
            require(frame.getJSONObject("request").getString("label") == label)
        }

        fun respond(frame: JSONObject, id: Int = frame.getInt("id")) {
            DesktopWorkerFrames.write(hostOutput, JSONObject().put("type", "httpReply").put("id", id)
                .put("reply", JSONObject().put("label", frame.getJSONObject("request").getString("label"))), 8192)
        }

        fun awaitQueued(request: Pending) {
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(3)
            while (request.thread.get().state != Thread.State.BLOCKED && System.nanoTime() < deadline) {
                require(!request.result.isDone)
                Thread.sleep(1)
            }
            require(request.thread.get().state == Thread.State.BLOCKED)
        }

        fun pendingOutput(): Int = hostInput.available()
        fun finish(): Future<*> = workers.submit { exchange.finish(JSONObject().put("type", "result").put("ok", true)) }

        override fun close() {
            runCatching { workerInput.close() }
            runCatching { workerOutput.close() }
            runCatching { hostInput.close() }
            runCatching { hostOutput.close() }
            workers.shutdownNow()
        }
    }
}
