package eu.kanade.tachiyomi.animesource.model;

import fi.iki.elonen.NanoHTTPD;

/**
 * Type-only compatibility for older Aniyomi source factories whose signatures
 * mention an extension-owned HTTP server. There is no listener or socket.
 */
public abstract class HttpServer {
    protected HttpServer() {}

    public abstract NanoHTTPD.Response serve(NanoHTTPD.IHTTPSession session);

    public final int getListeningPort() {
        throw new UnsupportedOperationException("Extension-owned HTTP servers are unavailable");
    }
}
