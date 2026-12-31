package android.util;
public final class Base64 {
  public static final int DEFAULT = 0, NO_PADDING = 1, NO_WRAP = 2, CRLF = 4, URL_SAFE = 8, NO_CLOSE = 16;
  public static byte[] decode(String text, int flags) {
    if (text.length() > 6000000) throw new IllegalArgumentException();
    return ((flags & URL_SAFE) != 0 ? java.util.Base64.getUrlDecoder() : java.util.Base64.getDecoder())
      .decode(text.replaceAll("[\\r\\n\\t ]", ""));
  }
  public static byte[] decode(byte[] bytes, int flags) { return decode(new String(bytes, java.nio.charset.StandardCharsets.US_ASCII), flags); }
  public static String encodeToString(byte[] bytes, int flags) {
    java.util.Base64.Encoder encoder = (flags & URL_SAFE) != 0 ? java.util.Base64.getUrlEncoder() : java.util.Base64.getEncoder();
    return ((flags & NO_PADDING) != 0 ? encoder.withoutPadding() : encoder).encodeToString(bytes);
  }
  public static byte[] encode(byte[] bytes, int flags) { return encodeToString(bytes, flags).getBytes(java.nio.charset.StandardCharsets.US_ASCII); }
}
