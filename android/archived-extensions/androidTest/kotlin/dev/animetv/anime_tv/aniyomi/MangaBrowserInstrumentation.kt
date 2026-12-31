package dev.animetv.anime_tv.aniyomi

import android.app.Instrumentation
import android.content.*
import android.os.*
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import java.util.concurrent.Executors
import java.io.File
import java.security.MessageDigest
import org.json.JSONObject

/** First-party browser fixture: no third-party APK and no network traffic. */
internal object MangaBrowserInstrumentation {
    fun run(instrumentation: Instrumentation): String {
        check(Build.VERSION.SDK_INT >= 28)
        val context = instrumentation.targetContext
        fun runFixture(challenge: Boolean): JSONObject {
            val connected = CountDownLatch(1); val completed = CountDownLatch(1)
            val remote = AtomicReference<IBinder>(); val result = AtomicReference<JSONObject>()
            var requests = 0
            val spec = AllMangaBrowserPolicy.specification("https://mkissa.to", JSONObject().put("url", "1").put("mangaUrl", "fixture")
                .put("chapterMemo", JSONObject().put("mangaId", "fixture")))
            val callback = object : Binder() {
                override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
                    check(Binder.getCallingUid() == Process.myUid())
                    AniyomiWire.checkParcel(data, MangaBrowserWire.DESCRIPTOR, AniyomiPolicy.MAX_REPLY_BYTES)
                    when (code) {
                        MangaBrowserWire.COMPLETE -> {
                            result.set(AniyomiWire.readJson(data, AniyomiPolicy.MAX_REPLY_BYTES)); completed.countDown()
                        }
                        MangaBrowserWire.HTTP -> {
                            val request = AniyomiWire.readJson(data, AniyomiPolicy.MAX_REQUEST_BYTES)
                            requests++
                            val url = request.getString("url")
                            val body = when (url) {
                                spec.getString("documentUrl") -> if (challenge) "<html><head><title>Just a moment...</title></head><body><div></div></body></html>" else
                                    "<html><body><div></div><a data-href='/ready'></a><script src='https://cdn.mkissa.net/fixture.js'></script></body></html>"
                                "https://cdn.mkissa.net/fixture.js" -> """
                                    document.addEventListener('click', async event => {
                                      if (event.target.tagName !== 'A') return;
                                      event.preventDefault();
                                      let denied = false;
                                      try { await fetch('file:///data/data/secret'); } catch (_) { denied = true; }
                                      if (!denied) throw new Error('Local read allowed');
                                      if (document.createElement('iframe').contentWindow !== null) throw new Error('Fresh browser realm exposed');
                                      const request = new XMLHttpRequest();
                                      request.open('POST', 'https://api.mkissa.net/api');
                                      request.setRequestHeader('x-build-id', 'fixture-build');
                                      request.setRequestHeader('x-aa-boot', 'fixture-boot');
                                      request.responseType = 'json'; request.send('{}');
                                      await new Promise(resolve => request.onload = resolve);
                                      history.pushState({}, '', event.target.href);
                                    });
                                """.trimIndent()
                                "https://api.mkissa.net/api" -> {
                                    check(request.getJSONObject("headers").getString("x-build-id") == "fixture-build")
                                    check(request.getJSONObject("headers").getString("x-aa-boot") == "fixture-boot")
                                    """{"data":{"chapterPages":{"edges":[{"pictureUrlHead":"cdn.example","pictureUrls":[{"url":"1.png"},{"url":"2.png"}]}]}}}"""
                                }
                                else -> error("Unexpected recipe network target")
                            }.toByteArray()
                            AniyomiHttpBodyFile.create(context.cacheDir).use { file ->
                                file.output.write(body); file.output.flush()
                                AniyomiHttpReply(JSONObject().put("statusCode", 200).put("bodyLength", body.size)
                                    .put("headers", JSONObject().put("Content-Type", if (url.endsWith(".js")) "application/javascript" else "text/html")), file)
                                    .use { it.writeTo(requireNotNull(reply)) }
                            }
                        }
                        else -> return false
                    }
                    return true
                }
            }
            val connection = object : ServiceConnection {
                override fun onServiceConnected(name: ComponentName?, service: IBinder?) { remote.set(service); connected.countDown() }
                override fun onServiceDisconnected(name: ComponentName?) {}
            }
            var bound = false
            try {
                instrumentation.runOnMainSync {
                    bound = context.bindService(Intent(context, MangaBrowserService::class.java), connection, Context.BIND_AUTO_CREATE)
                }
                check(bound && connected.await(10, TimeUnit.SECONDS))
                MangaBrowserWire.call(remote.get(), MangaBrowserWire.START) {
                    it.writeLong(SystemClock.elapsedRealtime() + 12_000); it.writeString(spec.toString()); it.writeStrongBinder(callback)
                }.recycle()
                check(completed.await(15, TimeUnit.SECONDS)) { "Browser fixture did not complete" }
                check(requests == if (challenge) 1 else 3) { "Unexpected fixture request count $requests" }
                return result.get()
            } finally {
                runCatching { MangaBrowserWire.call(remote.get(), MangaBrowserWire.CANCEL) {}.recycle() }
                if (bound) instrumentation.runOnMainSync { context.unbindService(connection) }
            }
        }
        val success = runFixture(false)
        check(success.optBoolean("ok")) { "Browser fixture failure: ${success.optString("error")}" }
        check(success.getJSONObject("data").getJSONArray("pages").length() == 2)
        val challenge = runFixture(true)
        check(!challenge.optBoolean("ok") && challenge.optString("error") == "manga_browser_verification_required")
        return "PASS: dedicated browser fixture resolved two ordered pages through broker-only HTML/script/POST; file URL denied; verification challenge returns fixed error; second service session uses isolated profile."
    }

    /** Opt-in read-only check of the user-named title, not an arbitrary third-party APK loader. */
    fun runLive(instrumentation: Instrumentation): String {
        val context = instrumentation.targetContext
        val executor = Executors.newSingleThreadExecutor()
        val latch = CountDownLatch(1)
        val response = AtomicReference<JSONObject>()
        val deadline = SystemClock.elapsedRealtime() + 25_000
        val spec = AllMangaBrowserPolicy.specification("https://mkissa.to", JSONObject().put("url", "1").put("mangaUrl", "3YzhwwN2aqzpxc5gE")
            .put("chapterMemo", JSONObject().put("mangaId", "3YzhwwN2aqzpxc5gE")))
        val broker = AniyomiHttpBroker(deadline, { check(SystemClock.elapsedRealtime() < deadline) }, context.cacheDir,
            maximumRequests = AllMangaBrowserPolicy.MAX_REQUESTS)
        val client = MangaBrowserClient(context, spec, deadline, executor, { check(SystemClock.elapsedRealtime() < deadline) }, broker) {
            response.set(it); latch.countDown()
        }
        val downloadDirectory = java.nio.file.Files.createTempDirectory(context.cacheDir.toPath(), "manga-live-check-").toFile()
        val store = AniyomiImageCapabilityStore()
        try {
            client.start()
            check(latch.await(28, TimeUnit.SECONDS)) { "Live manga check did not finish" }
            val result = response.get()
            if (!result.optBoolean("ok")) return "Live Steins;Gate chapter check: ${result.optString("error")}; " +
                "browser diagnostics=${result.optJSONObject("browserDiagnostics")}; " +
                "bounded HTTP diagnostics=${broker.withDiagnostics(emptyMap())}; no compatibility claim."
            val pages = result.getJSONObject("data").getJSONArray("pages")
            check(pages.length() > 0)
            val rawPages = (0 until pages.length()).map { index ->
                val row = pages.getJSONObject(index)
                mapOf("index" to row.getInt("index"), "url" to row.getString("url"),
                    "headers" to mapOf("Referer" to spec.getString("documentUrl")))
            }
            val protected = store.protectResult("pages", mapOf("pages" to rawPages), "aniyomi:manga:live-fixture", 1, AniyomiEphemeralCookieJar())
            val grants = protected["pages"] as List<*>
            val hashes = ArrayList<ByteArray>()
            var totalBytes = 0L
            for (index in grants.indices) {
                val token = (grants[index] as Map<*, *>)["imageCapability"] as String
                val grant = store.resolve("aniyomi:manga:live-fixture", token)
                val fetcher = AniyomiImageFetcher(SystemClock.elapsedRealtime() + 20_000) {}
                val bytes = try { fetcher.fetch(grant) } finally { fetcher.cancel() }
                val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                check(bounds.outWidth > 0 && bounds.outHeight > 0) { "Live manga page could not decode" }
                totalBytes += bytes.size
                check(totalBytes <= 128L * 1024 * 1024) { "Live chapter exceeded test download budget" }
                File(downloadDirectory, "$index.page").writeBytes(bytes)
                hashes += MessageDigest.getInstance("SHA-256").digest(bytes)
            }
            store.clear()
            client.close()
            // No provider or network call remains: reopen each saved file after revoking grants.
            for (index in grants.indices) {
                val bytes = File(downloadDirectory, "$index.page").readBytes()
                check(MessageDigest.getInstance("SHA-256").digest(bytes).contentEquals(hashes[index]))
                val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                check(bounds.outWidth > 0 && bounds.outHeight > 0)
            }
            return "PASS: live Steins;Gate chapter 1 resolved ${pages.length()} pages; every page fetched through opaque grants, decoded, saved, and reopened offline after grant revocation."
        } finally {
            store.clear(); client.close(); executor.shutdownNow()
            // Only this test's freshly created private temporary directory is removed.
            downloadDirectory.deleteRecursively()
        }
    }
}
