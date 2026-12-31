package dev.animetv.anime_tv.aniyomi

import android.app.Service
import android.content.Intent
import android.graphics.Bitmap
import android.os.*
import android.util.Base64
import android.webkit.*
import java.io.ByteArrayInputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicInteger
import org.json.JSONObject
import org.jsoup.Jsoup

/** Only app-owned recipes run here. Never loads an APK, Flutter, accounts, or provider preferences. */
internal class MangaBrowserService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    @Volatile private var session: Session? = null
    private var view: WebView? = null
    private var browserUserAgent: String? = null

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= 28 && profileInitialized.compareAndSet(false, true)) {
            WebView.setDataDirectorySuffix("tetotv_manga_recipe")
        }
        browserUserAgent = runCatching { WebSettings.getDefaultUserAgent(this) }.getOrNull()
    }

    override fun onBind(intent: Intent?): IBinder = object : Binder() {
        override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
            require(Binder.getCallingUid() == Process.myUid())
            AniyomiWire.checkParcel(data, MangaBrowserWire.DESCRIPTOR)
            return when (code) {
                MangaBrowserWire.START -> {
                    val deadline = data.readLong()
                    val spec = AllMangaBrowserPolicy.validateSpecification(AniyomiWire.readJson(data, 8192))
                    val callback = requireNotNull(data.readStrongBinder())
                    require(data.dataAvail() == 0 && deadline > SystemClock.elapsedRealtime())
                    val work = synchronized(this@MangaBrowserService) {
                        check(session == null) { "manga_browser_busy" }
                        Session(spec, deadline, callback).also { session = it }
                    }
                    io.execute { start(work) }
                    reply?.writeNoException()
                    true
                }
                MangaBrowserWire.CANCEL -> {
                    require(data.dataAvail() == 0)
                    session?.finish("manga_browser_cancelled")
                    reply?.writeNoException()
                    true
                }
                else -> super.onTransact(code, data, reply, flags)
            }
        }
    }

    private fun start(work: Session) {
        try {
            val response = work.http(JSONObject().put("url", work.spec.getString("documentUrl")))
            val bytes = Base64.decode(response.getString("bodyBase64"), Base64.NO_WRAP)
            val document = Jsoup.parse(String(bytes, Charsets.UTF_8), work.spec.getString("documentUrl"))
            if (document.title().contains("Just a moment", ignoreCase = true) || document.select(".captcha-overlay--visible,#challenge-running").isNotEmpty()) {
                work.finish("manga_browser_verification_required"); return
            }
            check(response.optInt("statusCode") in 200..299)
            // Reader chrome, media, frames, analytics, and external CSS are unnecessary to resolve pages.
            document.select("iframe,object,embed,img,video,audio,link,meta[http-equiv]").remove()
            document.select("script[src]").forEach { script ->
                val allowed = runCatching { AllMangaBrowserPolicy.networkRequest(work.spec,
                    JSONObject().put("url", script.absUrl("src"))) }.isSuccess
                if (!allowed) script.remove() else script.attr("src", script.absUrl("src"))
            }
            document.head().prependElement("script").append(MangaBrowserScript.forChapter(work.spec.getString("chapterPath")))
            val html = document.outerHtml()
            work.document = html.toByteArray(Charsets.UTF_8)
            main.post {
                try {
                    work.check()
                    val browser = WebView(this)
                    view = browser
                    browser.settings.apply {
                        javaScriptEnabled = true
                        domStorageEnabled = true
                        // Chromium skips interception altogether when blockNetworkLoads is true.
                        // Every resource is instead answered below (never null), under a response-
                        // header CSP that denies native fetch/XHR/WebSocket, frames and workers.
                        blockNetworkLoads = false
                        blockNetworkImage = true
                        loadsImagesAutomatically = false
                        allowFileAccess = false
                        allowContentAccess = false
                        @Suppress("DEPRECATION")
                        allowFileAccessFromFileURLs = false
                        @Suppress("DEPRECATION")
                        allowUniversalAccessFromFileURLs = false
                        mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
                        setSupportMultipleWindows(false)
                        javaScriptCanOpenWindowsAutomatically = false
                        cacheMode = WebSettings.LOAD_NO_CACHE
                        browserUserAgent?.let { userAgentString = it }
                        safeBrowsingEnabled = false // No out-of-band URL reporting for this fixed recipe.
                    }
                    WebStorage.getInstance().deleteAllData()
                    CookieManager.getInstance().apply {
                        setAcceptCookie(false)
                        setAcceptThirdPartyCookies(browser, false)
                        removeAllCookies(null)
                    }
                    ServiceWorkerController.getInstance().serviceWorkerWebSettings.blockNetworkLoads = true
                    browser.addJavascriptInterface(work, "TetoMangaRecipe")
                    browser.webChromeClient = object : WebChromeClient() {
                        // Site console text may contain titles, page URLs or tokens.
                        override fun onConsoleMessage(message: ConsoleMessage?): Boolean {
                            if (message?.messageLevel() == ConsoleMessage.MessageLevel.ERROR) work.scriptError()
                            return true
                        }
                        override fun onPermissionRequest(request: PermissionRequest) = request.deny()
                        override fun onGeolocationPermissionsShowPrompt(origin: String?, callback: GeolocationPermissions.Callback?) {
                            callback?.invoke(origin, false, false)
                        }
                        override fun onShowFileChooser(webView: WebView?, callback: ValueCallback<Array<android.net.Uri>>?, params: FileChooserParams?): Boolean {
                            callback?.onReceiveValue(null); return true
                        }
                    }
                    browser.webViewClient = object : WebViewClient() {
                        override fun shouldInterceptRequest(webView: WebView?, request: WebResourceRequest): WebResourceResponse {
                            return try {
                                work.check()
                                if (request.url.toString() == work.spec.getString("documentUrl") && request.method == "GET") {
                                    return WebResourceResponse("text/html", "UTF-8", 200, "OK", work.responseHeaders,
                                        ByteArrayInputStream(requireNotNull(work.document)))
                                }
                                val result = work.http(JSONObject().put("url", request.url.toString()).put("method", request.method)
                                    .put("headers", JSONObject(request.requestHeaders)))
                                val status = result.optInt("statusCode", 502)
                                // Browser redirects are never delegated to Chromium's network stack.
                                if (status !in 200..299) blocked() else {
                                    val headers = result.optJSONObject("headers") ?: JSONObject()
                                    val type = headers.keys().asSequence().firstOrNull { it.equals("content-type", true) }
                                        ?.let { headers.optString(it) }?.substringBefore(';') ?: "application/javascript"
                                    WebResourceResponse(type, "UTF-8", 200, "OK",
                                        work.responseHeaders,
                                        ByteArrayInputStream(Base64.decode(result.getString("bodyBase64"), Base64.NO_WRAP)))
                                }
                            } catch (_: Exception) { work.blockedRequests.incrementAndGet(); blocked() }
                        }
                        override fun shouldOverrideUrlLoading(webView: WebView?, request: WebResourceRequest): Boolean = true
                        override fun onPageStarted(webView: WebView?, url: String?, favicon: Bitmap?) {
                            if (url != work.spec.getString("documentUrl")) work.finish("manga_browser_navigation_blocked")
                        }
                        override fun onRenderProcessGone(webView: WebView?, detail: RenderProcessGoneDetail?): Boolean {
                            work.finish("manga_browser_unavailable"); return true
                        }
                    }
                    browser.loadUrl(work.spec.getString("documentUrl"))
                    main.postDelayed({ work.finish("manga_browser_timeout") },
                        (work.deadline - SystemClock.elapsedRealtime()).coerceAtLeast(1))
                } catch (_: Throwable) { work.finish("manga_browser_unavailable") }
            }
        } catch (_: Exception) { work.finish("manga_browser_load_failed") }
    }

    private fun blocked() = WebResourceResponse("text/plain", "UTF-8", 403, "Blocked", emptyMap(), ByteArrayInputStream(byteArrayOf()))

    /** Exposes only brokered HTTPS and a bounded chapter result; not a generic native invocation bridge. */
    inner class Session(val spec: JSONObject, val deadline: Long, private val callback: IBinder) {
        private val done = AtomicBoolean(false)
        private val receivedBytes = AtomicLong()
        private val phase = AtomicInteger()
        private val scriptErrors = AtomicInteger()
        private val apiRequests = AtomicInteger()
        val blockedRequests = AtomicInteger()
        @Volatile var document: ByteArray? = null
        val responseHeaders = mapOf(
            "Access-Control-Allow-Origin" to spec.getString("origin"),
            "Content-Security-Policy" to ("default-src 'none'; script-src 'unsafe-inline' 'unsafe-eval' " +
                spec.getString("origin") + " https://cdn.mkissa.net; connect-src 'none'; img-src 'none'; " +
                "frame-src 'none'; object-src 'none'; worker-src 'none'; media-src 'none'; " +
                "style-src 'unsafe-inline' https://cdn.mkissa.net; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"),
            "Cache-Control" to "no-store",
        )
        fun check() { check(!done.get() && session === this && SystemClock.elapsedRealtime() < deadline) }
        fun http(request: JSONObject): JSONObject {
            check()
            val headers = request.optJSONObject("headers") ?: JSONObject()
            browserUserAgent?.let { headers.put("User-Agent", it) }
            request.put("headers", headers)
            val validated = AllMangaBrowserPolicy.networkRequest(spec, request)
            if (android.net.Uri.parse(validated.getString("url")).host == "api.mkissa.net") apiRequests.incrementAndGet()
            val parcel = MangaBrowserWire.call(callback, MangaBrowserWire.HTTP) {
                it.writeString(validated.toString())
            }
            return try {
                AniyomiHttpReply.readFrom(parcel, ::check).also {
                    val encodedLength = it.optString("bodyBase64", "").length.toLong()
                    check(receivedBytes.addAndGet(encodedLength * 3 / 4) <= 16L * 1024 * 1024)
                }
            } finally { parcel.recycle() }
        }
        @JavascriptInterface fun request(raw: String): String = try {
            http(JSONObject(AniyomiPolicy.boundedJsonText(raw, AniyomiPolicy.MAX_REQUEST_BYTES))).toString()
        } catch (_: Exception) { blockedRequests.incrementAndGet(); "{\"error\":\"manga_browser_load_failed\"}" }
        @JavascriptInterface fun progress(value: Int) { if (value in 1..3) phase.updateAndGet { maxOf(it, value) } }
        @JavascriptInterface fun scriptError() { scriptErrors.updateAndGet { (it + 1).coerceAtMost(1000) } }
        @JavascriptInterface fun pages(raw: String) {
            try {
                check()
                val validated = AllMangaBrowserPolicy.pages(spec, raw)
                finish(null, JSONObject(validated).toString())
            } catch (_: Exception) { finish("manga_browser_no_pages") }
        }
        @JavascriptInterface fun verificationRequired() = finish("manga_browser_verification_required")
        fun finish(error: String?, result: String? = null) {
            if (!done.compareAndSet(false, true)) return
            val data = Parcel.obtain()
            try {
                data.writeInterfaceToken(MangaBrowserWire.DESCRIPTOR)
                data.writeString(JSONObject().put("ok", error == null).apply {
                    if (error != null) {
                        put("error", error)
                        // Only fixed phases and counters: never site text, title, URL, or tokens.
                        put("browserDiagnostics", JSONObject().put("phase", phase.get())
                            .put("scriptErrors", scriptErrors.get()).put("apiRequests", apiRequests.get().coerceIn(0, 1000))
                            .put("blockedRequests", blockedRequests.get().coerceIn(0, 1000)))
                    } else put("data", JSONObject(requireNotNull(result)))
                }.toString())
                callback.transact(MangaBrowserWire.COMPLETE, data, null, IBinder.FLAG_ONEWAY)
            } catch (_: Exception) { /* Disconnected/cancelled host owns teardown. */ }
            finally { data.recycle() }
            main.post {
                view?.apply { stopLoading(); removeJavascriptInterface("TetoMangaRecipe"); clearCache(true); destroy() }
                view = null
                document = null
                runCatching { WebStorage.getInstance().deleteAllData() }
                synchronized(this@MangaBrowserService) { if (session === this) session = null }
                stopSelf()
            }
        }
    }
    override fun onDestroy() {
        session?.finish("manga_browser_cancelled")
        io.shutdownNow()
        super.onDestroy()
    }
    companion object { private val profileInitialized = AtomicBoolean(false) }
}

internal object MangaBrowserWire {
    const val DESCRIPTOR = "dev.animetv.anime_tv.manga.recipe.v1"
    const val START = IBinder.FIRST_CALL_TRANSACTION
    const val CANCEL = IBinder.FIRST_CALL_TRANSACTION + 1
    const val COMPLETE = IBinder.FIRST_CALL_TRANSACTION + 2
    const val HTTP = IBinder.FIRST_CALL_TRANSACTION + 3
    fun call(remote: IBinder, code: Int, write: (Parcel) -> Unit): Parcel {
        val data = Parcel.obtain(); val reply = Parcel.obtain()
        try {
            data.writeInterfaceToken(DESCRIPTOR); write(data)
            check(remote.transact(code, data, reply, 0)); reply.readException(); return reply
        } catch (error: Throwable) { reply.recycle(); throw error }
        finally { data.recycle() }
    }
}
