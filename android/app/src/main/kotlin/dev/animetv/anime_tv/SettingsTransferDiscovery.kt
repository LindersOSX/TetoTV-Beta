package dev.animetv.anime_tv

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address

/** Foreground-only DNS-SD. Public location metadata only: NEVER PINs or keys. */
internal class SettingsTransferDiscovery(context: Context) {
    private val manager = context.applicationContext.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val main = Handler(Looper.getMainLooper())
    private var discovery: NsdManager.DiscoveryListener? = null
    private var registration: NsdManager.RegistrationListener? = null
    private var discoveryGeneration = 0
    private var registrationGeneration = 0
    private var pendingDiscovery: MethodChannel.Result? = null
    private var pendingRegistration: MethodChannel.Result? = null
    private val devices = linkedMapOf<String, Map<String, Any>>()
    private val seen = linkedSetOf<String>()
    private val queue = ArrayDeque<NsdServiceInfo>()
    private val resolveAttempts = mutableMapOf<String, Int>()
    private var resolving = false

    fun advertise(session: String?, port: Int?, television: Boolean, result: MethodChannel.Result) {
        if (session == null || !Regex("[A-Za-z0-9_-]{22}").matches(session) || port == null || port !in 1024..65535) {
            result.error("TRANSFER_DISCOVERY_INVALID", "Invalid local transfer metadata.", null)
            return
        }
        stopAdvertisement()
        val generation = ++registrationGeneration
        pendingRegistration = result
        val kind = if (television) "TetoTV TV" else "TetoTV phone or tablet"
        val info = NsdServiceInfo().apply {
            serviceName = "$kind ${session.take(4)}"
            serviceType = TYPE
            setPort(port)
            setAttribute("v", "2")
            setAttribute("session", session)
            setAttribute("name", kind)
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(serviceInfo: NsdServiceInfo) { main.post {
                if (generation != registrationGeneration) {
                    runCatching { manager.unregisterService(this) }
                    return@post
                }
                pendingRegistration?.success(null)
                pendingRegistration = null
            } }
            override fun onRegistrationFailed(serviceInfo: NsdServiceInfo, errorCode: Int) { main.post {
                if (generation != registrationGeneration) return@post
                pendingRegistration?.error("TRANSFER_DISCOVERY_UNAVAILABLE", "Nearby advertising is unavailable.", null)
                pendingRegistration = null
                registration = null
            } }
            override fun onServiceUnregistered(serviceInfo: NsdServiceInfo) = Unit
            override fun onUnregistrationFailed(serviceInfo: NsdServiceInfo, errorCode: Int) = Unit
        }
        registration = listener
        try { manager.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener) }
        catch (_: Exception) { stopAdvertisement() }
        main.postDelayed({
            if (generation == registrationGeneration && pendingRegistration != null) stopAdvertisement()
        }, 5000)
    }

    fun start(result: MethodChannel.Result) {
        stopDiscovery()
        val generation = ++discoveryGeneration
        pendingDiscovery = result
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) { main.post {
                if (generation != discoveryGeneration) {
                    runCatching { manager.stopServiceDiscovery(this) }
                    return@post
                }
                pendingDiscovery?.success(null)
                pendingDiscovery = null
            } }
            override fun onServiceFound(service: NsdServiceInfo) { main.post {
                if (generation != discoveryGeneration || !sameType(service.serviceType) ||
                    service.serviceName.length > 64 || seen.size >= 32) return@post
                if (seen.add(service.serviceName)) {
                    queue.addLast(service)
                    resolveNext(generation)
                }
            } }
            override fun onServiceLost(service: NsdServiceInfo) { main.post {
                if (generation != discoveryGeneration) return@post
                seen.remove(service.serviceName)
                resolveAttempts.remove(service.serviceName)
                devices.remove(service.serviceName)
                queue.removeAll { it.serviceName == service.serviceName }
            } }
            override fun onDiscoveryStopped(serviceType: String) = Unit
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) { main.post {
                if (generation == discoveryGeneration) stopDiscovery()
            } }
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit
        }
        discovery = listener
        try { manager.discoverServices(TYPE, NsdManager.PROTOCOL_DNS_SD, listener) }
        catch (_: Exception) { stopDiscovery() }
        main.postDelayed({
            if (generation == discoveryGeneration && pendingDiscovery != null) stopDiscovery()
        }, 5000)
    }

    @Suppress("DEPRECATION")
    private fun resolveNext(generation: Int) {
        if (generation != discoveryGeneration || resolving || queue.isEmpty()) return
        val service = queue.removeFirst()
        resolveAttempts[service.serviceName] = (resolveAttempts[service.serviceName] ?: 0) + 1
        resolving = true
        val listener = object : NsdManager.ResolveListener {
            override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) { main.post {
                if (generation != discoveryGeneration) return@post
                resolving = false
                if (seen.contains(service.serviceName) &&
                    (resolveAttempts[service.serviceName] ?: 0) < 3) {
                    // Older TV NSD stacks sometimes report a transient busy
                    // resolver after a previous scan. Retry serially, not in parallel.
                    queue.addLast(service)
                    main.postDelayed({ resolveNext(generation) }, 300)
                } else {
                    seen.remove(service.serviceName)
                    resolveAttempts.remove(service.serviceName)
                    resolveNext(generation)
                }
            } }
            override fun onServiceResolved(info: NsdServiceInfo) { main.post {
                if (generation != discoveryGeneration) return@post
                resolving = false
                if (seen.contains(service.serviceName)) {
                    val attrs = info.attributes
                    val version = attrs["v"]?.toString(Charsets.UTF_8)
                    val session = attrs["session"]?.takeIf { it.size == 22 }?.toString(Charsets.UTF_8)
                    val name = attrs["name"]?.takeIf { it.size <= 64 }?.toString(Charsets.UTF_8)
                    val host = if (Build.VERSION.SDK_INT >= 34) info.hostAddresses.firstOrNull { it is Inet4Address && isPrivate(it) }
                        else info.host
                    if (version == "2" && session != null && Regex("[A-Za-z0-9_-]{22}").matches(session) &&
                        name != null && name.isNotBlank() && !name.any { it.code < 32 || it.code == 127 } &&
                        host is Inet4Address && isPrivate(host) && info.port in 1024..65535 && devices.size < 16) {
                        devices[service.serviceName] = mapOf("version" to 2, "session" to session,
                            "name" to "$name ${session.take(4)}", "host" to host.hostAddress.orEmpty(), "port" to info.port)
                    }
                }
                resolveNext(generation)
            } }
        }
        try { manager.resolveService(service, listener) }
        catch (_: Exception) { resolving = false; resolveNext(generation) }
        // Do not launch parallel legacy resolves: ERROR_ALREADY_ACTIVE is
        // common on TVs. A fresh scan resets any stuck callback queue.
    }

    fun snapshot(): List<Map<String, Any>> = devices.values.take(16).toList()

    fun stopDiscovery() {
        discoveryGeneration++
        pendingDiscovery?.error("TRANSFER_DISCOVERY_ENDED", "Nearby search ended. Try again.", null)
        pendingDiscovery = null
        discovery?.let { runCatching { manager.stopServiceDiscovery(it) } }
        discovery = null
        devices.clear()
        seen.clear()
        queue.clear()
        resolveAttempts.clear()
        resolving = false
    }

    private fun stopAdvertisement() {
        registrationGeneration++
        pendingRegistration?.error("TRANSFER_DISCOVERY_ENDED", "Nearby advertising ended. Try again.", null)
        pendingRegistration = null
        registration?.let { runCatching { manager.unregisterService(it) } }
        registration = null
    }

    fun close() { stopDiscovery(); stopAdvertisement() }

    companion object {
        private const val TYPE = "_tetotv-xfer._tcp."
        private fun sameType(type: String) = type.trimEnd('.') == TYPE.trimEnd('.')
        private fun isPrivate(host: Inet4Address): Boolean {
            val bytes = host.address.map { it.toInt() and 255 }
            return bytes[0] == 10 || (bytes[0] == 172 && bytes[1] in 16..31) ||
                (bytes[0] == 192 && bytes[1] == 168)
        }
    }
}
