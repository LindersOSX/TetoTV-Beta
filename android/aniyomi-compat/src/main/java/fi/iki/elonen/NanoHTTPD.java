package fi.iki.elonen;

import java.io.InputStream;
import java.util.List;
import java.util.Map;

/**
 * Names and signatures used by a legacy source ABI, not a web server.
 * No API opens a socket, constructs a response, or accepts a request.
 */
public final class NanoHTTPD {
    private NanoHTTPD() {}

    public enum Method { GET, PUT, POST, DELETE, HEAD, OPTIONS, TRACE, CONNECT, PATCH }

    public interface IHTTPSession {
        Map<String, String> getHeaders();
        Method getMethod();
        Map<String, List<String>> getParameters();
        String getQueryParameterString();
        String getUri();
    }

    public static final class Response {
        private Response() {}

        public interface IStatus {
            int getRequestStatus();
            String getDescription();
        }

        public enum Status implements IStatus {
            FORBIDDEN;

            @Override public int getRequestStatus() { return 403; }
            @Override public String getDescription() { return "403 Forbidden"; }
        }

        public void addHeader(String name, String value) { throw unavailable(); }
        public void setGzipEncoding(boolean enabled) { throw unavailable(); }
    }

    public static Response newChunkedResponse(Response.IStatus status, String contentType, InputStream body) {
        throw unavailable();
    }

    public static Response newFixedLengthResponse(
        Response.IStatus status, String contentType, InputStream body, long length
    ) {
        throw unavailable();
    }

    public static Response newFixedLengthResponse(Response.IStatus status, String contentType, String body) {
        throw unavailable();
    }

    private static UnsupportedOperationException unavailable() {
        return new UnsupportedOperationException("Extension-owned HTTP servers are unavailable");
    }
}
