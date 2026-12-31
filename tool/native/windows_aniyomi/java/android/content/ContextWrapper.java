package android.content;
/** Android ABI inheritance only. A base-less wrapper never acquires host APIs. */
public class ContextWrapper extends Context {
  private Context base;
  public ContextWrapper(Context base) { this.base = base; }
  protected void attachBaseContext(Context value) {
    if (base != null) throw new IllegalStateException();
    base = value;
  }
  public Context getBaseContext() { return base; }
  @Override public Context getApplicationContext() { return base == null ? this : base.getApplicationContext(); }
  @Override public SharedPreferences getSharedPreferences(String name, int mode) {
    return base == null ? super.getSharedPreferences(name, mode) : base.getSharedPreferences(name, mode);
  }
}
