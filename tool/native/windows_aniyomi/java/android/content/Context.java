package android.content;
/** Desktop ABI only. The shared runtime overrides bounded in-memory preferences.
 * There is deliberately no real Android application context or host service. */
public abstract class Context {
  public static final int MODE_PRIVATE = 0;
  public Context getApplicationContext() { return this; }
  public SharedPreferences getSharedPreferences(String name, int mode) { throw denied(); }
  public Object getSystemService(String name) { throw denied(); }
  public java.io.File getFilesDir() { throw denied(); }
  public java.io.File getCacheDir() { throw denied(); }
  public String getPackageName() { return "dev.tetotv.extensionworker"; }
  private static UnsupportedOperationException denied() { return new UnsupportedOperationException("unsupported_context_capability"); }
}
