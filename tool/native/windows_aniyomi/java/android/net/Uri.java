package android.net;
import java.net.URI;
import java.net.URLDecoder;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.*;
/** Value-only URI ABI; opening a URI never grants transport or file access. */
public final class Uri {
  public static final Uri EMPTY = new Uri("");
  private final String value;
  private Uri(String value) { if (value.length() > 16384) throw new IllegalArgumentException(); this.value = value; }
  public static Uri parse(String value) { return new Uri(value); }
  private URI uri() { return URI.create(value.replace(" ", "%20")); }
  public String getScheme() { return uri().getScheme(); }
  public String getHost() { return uri().getHost(); }
  public int getPort() { return uri().getPort(); }
  public String getPath() { return uri().getPath(); }
  public String getEncodedPath() { return uri().getRawPath(); }
  public String getQuery() { return uri().getQuery(); }
  public String getFragment() { return uri().getFragment(); }
  public List<String> getPathSegments() { String path = getPath(); return path == null ? Collections.emptyList() : Arrays.asList(path.replaceFirst("^/", "").split("/")); }
  public String getLastPathSegment() { List<String> parts = getPathSegments(); return parts.isEmpty() ? null : parts.get(parts.size() - 1); }
  public String getQueryParameter(String name) { List<String> values = getQueryParameters(name); return values.isEmpty() ? null : values.get(0); }
  public List<String> getQueryParameters(String name) {
    String query = uri().getRawQuery(); List<String> values = new ArrayList<>();
    if (query != null) for (String pair : query.split("&")) { String[] kv = pair.split("=", 2); if (decode(kv[0]).equals(name)) values.add(kv.length > 1 ? decode(kv[1]) : ""); }
    return values;
  }
  public Set<String> getQueryParameterNames() {
    Set<String> names = new LinkedHashSet<>(); String query = uri().getRawQuery();
    if (query != null) for (String pair : query.split("&")) names.add(decode(pair.split("=", 2)[0])); return names;
  }
  public Builder buildUpon() { return new Builder(this); }
  public static String encode(String value) { return URLEncoder.encode(value, StandardCharsets.UTF_8).replace("+", "%20"); }
  public static String decode(String value) { return URLDecoder.decode(value.replace("+", "%2B"), StandardCharsets.UTF_8); }
  @Override public String toString() { return value; }
  @Override public boolean equals(Object other) { return other instanceof Uri && value.equals(((Uri) other).value); }
  @Override public int hashCode() { return value.hashCode(); }
  public static final class Builder {
    private String scheme, authority, path = "", query, fragment;
    public Builder() {}
    private Builder(Uri value) { URI uri = value.uri(); scheme = uri.getScheme(); authority = uri.getRawAuthority(); path = uri.getRawPath(); query = uri.getRawQuery(); fragment = uri.getRawFragment(); }
    public Builder scheme(String value) { scheme = value; return this; }
    public Builder authority(String value) { authority = value; return this; }
    public Builder encodedAuthority(String value) { authority = value; return this; }
    public Builder path(String value) { path = value; return this; }
    public Builder encodedPath(String value) { path = value; return this; }
    public Builder appendPath(String value) { return appendEncodedPath(encode(value)); }
    public Builder appendEncodedPath(String value) { path = (path == null ? "" : path) + (path != null && path.endsWith("/") ? "" : "/") + value; return this; }
    public Builder query(String value) { query = value; return this; }
    public Builder encodedQuery(String value) { query = value; return this; }
    public Builder clearQuery() { query = null; return this; }
    public Builder appendQueryParameter(String key, String value) { query = (query == null || query.isEmpty() ? "" : query + "&") + encode(key) + "=" + encode(value); return this; }
    public Builder fragment(String value) { fragment = value; return this; }
    public Uri build() { return parse((scheme == null ? "" : scheme + ":") + (authority == null ? "" : "//" + authority) + (path == null ? "" : path) + (query == null ? "" : "?" + query) + (fragment == null ? "" : "#" + fragment)); }
  }
}
