package android.os;
public final class SystemClock {
  public static long elapsedRealtime() { return System.nanoTime() / 1000000L; }
  public static long uptimeMillis() { return elapsedRealtime(); }
  public static void sleep(long millis) {
    if (millis < 0 || millis > 30000) throw new IllegalArgumentException();
    try { Thread.sleep(millis); } catch (InterruptedException ex) { Thread.currentThread().interrupt(); }
  }
}
