package dev.animetv.anime_tv.aniyomi

import dev.animetv.anime_tv.aniyomi.compat.AniyomiBrokerDiagnosticContext
import dev.animetv.anime_tv.aniyomi.compat.AniyomiBrokerInvalidResponse
import dev.animetv.anime_tv.aniyomi.compat.AniyomiBrokerNetworkFailure
import dev.animetv.anime_tv.aniyomi.compat.AniyomiBrokerUnsupportedCapability
import org.json.JSONObject
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException

/**
 * A worker has one duplex pipe to its trusted controller, even when the
 * compatibility runtime starts multiple asynchronous HTTP/hoster calls.
 * Keep sequence allocation, the request frame and its matching response in
 * one serial exchange. A final result must never wait for a non-cooperative
 * provider call to return, but must prevent any new request frame following it.
 */
internal class DesktopWorkerBrokerExchange(
    private val input: DataInputStream,
    private val output: DataOutputStream,
) {
    private val exchange = Any()
    private val admission = Any()
    private var sequence = 0
    private var finished = false
    private var broken = false

    fun request(request: JSONObject): JSONObject = synchronized(exchange) {
        val id = synchronized(admission) {
            if (finished) throw AniyomiBrokerNetworkFailure(
                AniyomiBrokerDiagnosticContext(reason = "network_cancelled_or_deadline"),
            )
            if (broken) throw AniyomiBrokerInvalidResponse()
            if (sequence >= AniyomiPolicy.MAX_HTTP_REQUESTS) {
                throw AniyomiBrokerUnsupportedCapability(
                    AniyomiBrokerDiagnosticContext(reason = "http_request_limit"),
                )
            }
            val next = sequence + 1
            try {
                DesktopWorkerFrames.write(output,
                    JSONObject().put("type", "http").put("id", next).put("request", request),
                    AniyomiPolicy.MAX_REQUEST_BYTES + 1024)
                sequence = next
            } catch (_: IOException) {
                broken = true
                throw AniyomiBrokerNetworkFailure(AniyomiBrokerDiagnosticContext(reason = "network_io"))
            } catch (_: Exception) {
                // A failed frame admission is not safe to retry on the same
                // pipe: no later caller may assume that the peer saw no bytes.
                broken = true
                throw AniyomiBrokerInvalidResponse()
            }
            next
        }
        try {
            val response = DesktopWorkerFrames.read(input, 6 * 1024 * 1024)
            require(response.getString("type") == "httpReply" && response.getInt("id") == id)
            response.getJSONObject("reply")
        } catch (_: IOException) {
            synchronized(admission) { broken = true }
            throw AniyomiBrokerNetworkFailure(AniyomiBrokerDiagnosticContext(reason = "network_io"))
        } catch (_: Exception) {
            synchronized(admission) { broken = true }
            throw AniyomiBrokerInvalidResponse()
        }
    }

    fun finish(result: JSONObject) = synchronized(admission) {
        check(!finished)
        // Do not take `exchange`: the hard process deadline still contains an
        // outstanding HTTP request, and the controller receives complete
        // frames in order. Any blocked sibling may finish reading its own
        // reply, but cannot write another request after this result.
        finished = true
        DesktopWorkerFrames.write(output, result, AniyomiPolicy.MAX_REPLY_BYTES)
    }
}

/** Bounded worker frame codec, also exercised directly by first-party checks. */
internal object DesktopWorkerFrames {
    fun read(input: DataInputStream, maximum: Int): JSONObject {
        val size = input.readInt()
        require(size in 2..maximum)
        val bytes = ByteArray(size)
        input.readFully(bytes)
        val text = bytes.toString(Charsets.UTF_8)
        AniyomiPolicy.boundedJsonText(text, maximum)
        return JSONObject(text)
    }

    fun write(output: DataOutputStream, value: JSONObject, maximum: Int) {
        val text = AniyomiPolicy.boundedText(value.toString(), maximum)
        val bytes = text.toByteArray(Charsets.UTF_8)
        synchronized(output) {
            output.writeInt(bytes.size)
            output.write(bytes)
            output.flush()
        }
    }
}
