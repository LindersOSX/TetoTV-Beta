package android.util;
/** Never forward provider logs (which can include credentials) to the host. */
public final class Log {
  public static int d(String tag, String message) { return 0; }
  public static int i(String tag, String message) { return 0; }
  public static int w(String tag, String message) { return 0; }
  public static int e(String tag, String message) { return 0; }
  public static int d(String tag, String message, Throwable error) { return 0; }
  public static int w(String tag, String message, Throwable error) { return 0; }
  public static int e(String tag, String message, Throwable error) { return 0; }
  public static boolean isLoggable(String tag, int level) { return false; }
}
